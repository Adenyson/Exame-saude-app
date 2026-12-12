import Flutter
import Foundation
import HealthKit

/// Canal nativo iOS.
///
/// LIMITE IMPORTANTE: registros clínicos do HealthKit (laudos, condições,
/// medicamentos vindos de provedores de saúde) são SOMENTE LEITURA.
/// Um app de terceiros NÃO consegue gravar um painel de laboratório
/// completo no app Saúde. Não existe API pública para isso.
///
/// O que este código faz, com autorização do usuário:
/// 1. Grava apenas tipos graváveis que façam sentido a partir do laudo,
///    hoje: glicemia (HKQuantityTypeIdentifier.bloodGlucose) SOMENTE se
///    houver glicose de verdade no laudo. HbA1c NUNCA é convertida em
///    glicose — são medidas diferentes.
/// 2. Devolve o FHIR JSON do painel completo para o app exportar/
///    compartilhar (arquivo), que é o caminho honesto no iOS.
final class HealthWriter {
  private static let channelName = "exame_saude/health_writer"
  private let store = HKHealthStore()

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    let writer = HealthWriter()
    channel.setMethodCallHandler { call, result in
      guard call.method == "importResults",
            let args = call.arguments as? [String: Any],
            let payload = args["payload"] as? String
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      writer.importResults(payload: payload, result: result)
    }
  }

  private func importResults(payload: String, result: @escaping FlutterResult) {
    guard HKHealthStore.isHealthDataAvailable() else {
      result("HealthKit indisponível neste aparelho. Nada foi gravado.")
      return
    }
    guard let data = payload.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let results = json["results"] as? [[String: Any]]
    else {
      result(FlutterError(code: "sem_dados", message: "Payload inválido.", details: nil))
      return
    }

    // Só glicemia de verdade vira amostra do HealthKit.
    let glucose = results.first {
      ($0["name"] as? String) == "Glicose" && ($0["value"] as? NSNumber) != nil
    }
    let fhirCount = (json["fhir"] as? [Any])?.count ?? results.count

    guard let glucose = glucose,
          let value = (glucose["value"] as? NSNumber)?.doubleValue,
          let glucoseType = HKQuantityType.quantityType(forIdentifier: .bloodGlucose)
    else {
      result(
        "No iOS o app Saúde não aceita gravar o laudo completo " +
        "(registros clínicos são somente leitura). " +
        "\(fhirCount) resultados ficaram prontos em FHIR JSON para exportar."
      )
      return
    }

    store.requestAuthorization(toShare: [glucoseType], read: []) { [weak self] ok, error in
      guard ok, let self = self else {
        result("Autorização negada. Nada foi gravado. \(error?.localizedDescription ?? "")")
        return
      }
      let quantity = HKQuantity(
        unit: HKUnit(from: "mg/dL"),
        doubleValue: value
      )
      let sample = HKQuantitySample(
        type: glucoseType,
        quantity: quantity,
        start: Date(),
        end: Date()
      )
      self.store.save(sample) { saved, saveError in
        if saved {
          result(
            "Glicemia gravada no app Saúde. O painel completo " +
            "(\(fhirCount) resultados) ficou em FHIR JSON para exportar, " +
            "porque o HealthKit não grava laudo completo."
          )
        } else {
          result("Não gravou: \(saveError?.localizedDescription ?? "erro desconhecido")")
        }
      }
    }
  }
}
