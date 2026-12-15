package com.adenyson.examesaude

import android.content.Intent
import android.os.Build
import java.io.File
import android.net.Uri
import androidx.health.connect.client.feature.ExperimentalPersonalHealthRecordApi
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.HealthConnectFeatures
import androidx.health.connect.client.permission.HealthPermission.Companion.PERMISSION_WRITE_MEDICAL_DATA
import androidx.health.connect.client.records.FhirVersion
import androidx.health.connect.client.request.CreateMedicalDataSourceRequest
import androidx.health.connect.client.request.UpsertMedicalResourceRequest
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/**
 * Canal nativo Android: grava o painel do laudo no Health Connect como
 * registros médicos FHIR (Observation de laboratório).
 *
 * A API de Medical Records é EXPERIMENTAL
 * (ExperimentalPersonalHealthRecordApi, connect-client 1.1.0-beta02+,
 * compilar com SDK Android 16) e depende do aparelho suportar
 * FEATURE_PERSONAL_HEALTH_RECORD. Se não suportar, nada é gravado e
 * o usuário recebe a explicação.
 */
@OptIn(ExperimentalPersonalHealthRecordApi::class)
class MainActivity : FlutterFragmentActivity() {

    private val channelName = "exame_saude/health_writer"

    // A permissão é pedida pela tela oficial do Health Connect.
    // Em app Flutter, o pedido usa o contrato do PermissionController;
    // aqui registramos o launcher na Activity.
    private var pendingResult: MethodChannel.Result? = null
    private var pendingPayload: String? = null

    private val requestPermissions = registerForActivityResult(
        androidx.health.connect.client.PermissionController
            .createRequestPermissionResultContract()
    ) { granted ->
        val result = pendingResult
        val payload = pendingPayload
        pendingResult = null
        pendingPayload = null
        if (result == null || payload == null) return@registerForActivityResult
        if (granted.contains(PERMISSION_WRITE_MEDICAL_DATA)) {
            writeToHealthConnect(payload, result)
        } else {
            result.success("Permissão negada. Nada foi gravado.")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "importResults") {
                    val payload = call.argument<String>("payload")
                    if (payload == null) {
                        result.error("sem_dados", "Nenhum resultado recebido.", null)
                    } else {
                        checkAndImport(payload, result)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun checkAndImport(payload: String, result: MethodChannel.Result) {
        // Distinguir os status: "instalado mas desatualizado" nao e
        // "indisponivel". A biblioteca 1.1.0-beta02 (registros medicos)
        // exige provedor do Health Connect mais novo que o de muitos
        // aparelhos; nesse caso o status e PROVIDER_UPDATE_REQUIRED.
        when (HealthConnectClient.getSdkStatus(this)) {
            HealthConnectClient.SDK_AVAILABLE -> Unit
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> {
                openHealthConnectInStore()
                result.success(
                    "O Health Connect está instalado, mas desatualizado " +
                        "para gravar registros médicos. Abri a Play Store: " +
                        "toque em Atualizar no Health Connect, volte aqui " +
                        "e toque em Importar de novo. Nada foi gravado ainda."
                )
                return
            }
            else -> {
                openHealthConnectInStore()
                result.success(
                    "Health Connect não encontrado neste aparelho. Abri a " +
                        "Play Store: instale/atualize o Health Connect, " +
                        "volte aqui e toque em Importar de novo. " +
                        "Nada foi gravado ainda."
                )
                return
            }
        }
        val client = HealthConnectClient.getOrCreate(this)
        val feature = client.features.getFeatureStatus(
            HealthConnectFeatures.FEATURE_PERSONAL_HEALTH_RECORD
        )
        if (feature != HealthConnectFeatures.FEATURE_STATUS_AVAILABLE) {
            // Registros medicos (PHR/FHIR) dependem da versao do
            // Health Connect do aparelho (recurso do Android 16);
            // atualizar o app da Play Store nao basta em Android
            // mais antigo. Caminho alternativo: salvar o FHIR em
            // arquivo e abrir o compartilhamento.
            val saved = saveFhirFile(payload)
            shareFhir(payload)
            result.success(
                "O Health Connect deste aparelho (Android " +
                    Build.VERSION.RELEASE + ") ainda não suporta " +
                    "registros médicos de laboratório; esse recurso " +
                    "exige Health Connect/Android recentes (Android 16). " +
                    "Nada foi gravado no Health Connect. Salvei os " +
                    "resultados em arquivo FHIR" +
                    (if (saved != null) " ($saved)" else "") +
                    " e abri o compartilhamento para você guardar/enviar."
            )
            return
        }
        CoroutineScope(Dispatchers.Main).launch {
            val granted = client.permissionController.getGrantedPermissions()
            if (granted.contains(PERMISSION_WRITE_MEDICAL_DATA)) {
                writeToHealthConnect(payload, result)
            } else {
                pendingResult = result
                pendingPayload = payload
                requestPermissions.launch(setOf(PERMISSION_WRITE_MEDICAL_DATA))
            }
        }
    }

    private fun saveFhirFile(payload: String): String? {
        return try {
            val dir = getExternalFilesDir(null) ?: filesDir
            val file = File(dir, "exame-saude-fhir.json")
            file.writeText(payload)
            file.absolutePath
        } catch (e: Exception) {
            null
        }
    }

    private fun shareFhir(payload: String) {
        try {
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "application/json"
                putExtra(Intent.EXTRA_SUBJECT, "Resultados de exame (FHIR)")
                putExtra(Intent.EXTRA_TEXT, payload)
            }
            startActivity(Intent.createChooser(send, "Guardar resultados do exame"))
        } catch (e: Exception) {
            // arquivo salvo continua sendo o caminho alternativo
        }
    }

    private fun openHealthConnectInStore() {
        val pkg = "com.google.android.apps.healthdata"
        val intents = listOf(
            Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg")),
            Intent(
                Intent.ACTION_VIEW,
                Uri.parse("https://play.google.com/store/apps/details?id=$pkg")
            ),
        )
        for (intent in intents) {
            try {
                startActivity(intent)
                return
            } catch (e: Exception) {
                // tenta o proximo; se nenhum abrir, a mensagem orienta
            }
        }
    }

    private fun writeToHealthConnect(
        payload: String,
        result: MethodChannel.Result,
    ) {
        CoroutineScope(Dispatchers.Main).launch {
            try {
                val client = HealthConnectClient.getOrCreate(this@MainActivity)
                val source = client.createMedicalDataSource(
                    CreateMedicalDataSourceRequest(
                        fhirBaseUri = Uri.parse("examesaude://laudos-importados"),
                        displayName = "Laudos importados (Exame Saúde)",
                        fhirVersion = FhirVersion(4, 0, 1),
                    )
                )
                val fhir: JSONArray = JSONObject(payload).getJSONArray("fhir")
                val requests = (0 until fhir.length()).map { i ->
                    UpsertMedicalResourceRequest(
                        source.id,
                        source.fhirVersion,
                        fhir.getJSONObject(i).toString(),
                    )
                }
                val written = client.upsertMedicalResources(requests)
                result.success(
                    "Pronto: ${written.size} resultados gravados no " +
                        "Health Connect. Confira em Registros médicos > " +
                        "Resultados de laboratório."
                )
            } catch (e: Exception) {
                result.error("falha_gravacao", e.message, null)
            }
        }
    }
}
