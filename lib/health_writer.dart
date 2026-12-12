import 'dart:convert';

import 'package:flutter/services.dart';

import 'lab_parser.dart';

/// Ponte com o código nativo (MethodChannel `exame_saude/health_writer`).
///
/// Android: grava registros médicos FHIR no Health Connect
/// (permissão WRITE_MEDICAL_DATA; recurso experimental, depende do aparelho).
///
/// iOS: o HealthKit NÃO aceita gravação de laudo completo por app de
/// terceiros — registros clínicos são somente leitura, vindos de
/// provedores de saúde. No iOS o nativo grava apenas tipos graváveis
/// que façam sentido (ex.: glicemia de verdade, se houver no laudo;
/// HbA1c nunca vira glicose) e devolve o FHIR JSON do painel completo
/// para exportar/compartilhar.
class HealthWriter {
  static const _channel = MethodChannel('exame_saude/health_writer');

  /// Envia os resultados revisados. Retorna uma mensagem para o usuário.
  static Future<String> importResults(List<LabResult> results) async {
    final payload = {
      'examDate': DateTime.now().toIso8601String(),
      'results': results.where((r) => r.included).map((r) => r.toJson()).toList(),
      'fhir': buildFhirObservations(results),
    };
    try {
      final message = await _channel.invokeMethod<String>(
        'importResults',
        {'payload': jsonEncode(payload)},
      );
      return message ?? 'Importação concluída.';
    } on PlatformException catch (e) {
      return 'Não gravou: ${e.message ?? e.code}';
    } on MissingPluginException {
      return 'Gravação nativa indisponível nesta plataforma.';
    }
  }

  /// FHIR R4 Observation (laboratório) para cada resultado incluído.
  static List<Map<String, dynamic>> buildFhirObservations(
      List<LabResult> results) {
    final now = DateTime.now().toUtc().toIso8601String();
    var i = 0;
    return results.where((r) => r.included).map((r) {
      i++;
      final obs = <String, dynamic>{
        'resourceType': 'Observation',
        'id': 'lab-import-$i',
        'status': 'final',
        'category': [
          {
            'coding': [
              {
                'system':
                    'http://terminology.hl7.org/CodeSystem/observation-category',
                'code': 'laboratory',
                'display': 'Laboratory',
              }
            ]
          }
        ],
        'code': {'text': r.name},
        'effectiveDateTime': now,
      };
      if (r.value != null) {
        obs['valueQuantity'] = {'value': r.value, 'unit': r.unit};
      } else if (r.valueText != null) {
        obs['valueString'] = r.valueText;
      }
      final range = <String, dynamic>{};
      if (r.refMin != null) {
        range['low'] = {'value': r.refMin, 'unit': r.unit};
      }
      if (r.refMax != null) {
        range['high'] = {'value': r.refMax, 'unit': r.unit};
      }
      if (range.isNotEmpty) obs['referenceRange'] = [range];
      return obs;
    }).toList();
  }
}
