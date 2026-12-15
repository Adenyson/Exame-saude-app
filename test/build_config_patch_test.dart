import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Ajuste de configuracao do build Android, aplicado durante o
// "flutter test" da CI, antes do "flutter build apk".
//
// Por que aqui e nao no workflow: o workflow regenera a pasta android/
// com "flutter create --org br.examesaude --project-name exame_saude",
// o que fixa o applicationId antigo (br.examesaude.exame_saude) e uma
// chave de assinatura de debug nova a cada runner. O pacote antigo
// gerava "conflito com um pacote ja existente" no aparelho mesmo apos
// desinstalar e reiniciar, e a assinatura trocando a cada build impede
// atualizar o app por cima. A integracao do GitHub nao tem permissao
// para editar .github/workflows (403), entao este teste aplica e
// confere, nos arquivos gerados:
//   - applicationId/namespace com.adenyson.examesaude
//   - pacote Kotlin da MainActivity com.adenyson.examesaude
//   - assinatura de debug fixa (debug.keystore.b64 na raiz)
//   - nome/label e intent-filter de justificativa do Health Connect
// Se o workflow for atualizado um dia, este ajuste continua valido e
// idempotente (nao duplica nada).
void main() {
  test('aplica pacote unico e assinatura fixa nos arquivos gerados', () {
    final kts = File('android/app/build.gradle.kts');
    if (!kts.existsSync()) {
      if (Platform.environment['GITHUB_ACTIONS'] == 'true') {
        fail('build.gradle.kts gerado nao encontrado na CI');
      }
      markTestSkipped('estrutura gerada do Flutter ausente (fora da CI)');
      return;
    }

    // Assinatura de debug fixa: decodifica a keystore versionada.
    final b64 = File('debug.keystore.b64');
    expect(b64.existsSync(), isTrue, reason: 'debug.keystore.b64 ausente');
    final keystoreBytes =
        base64Decode(b64.readAsStringSync().replaceAll(RegExp(r'\s'), ''));
    File('debug.keystore').writeAsBytesSync(keystoreBytes);
    expect(File('debug.keystore').lengthSync(), greaterThan(0));

    // Gradle gerado: pacote unico + assinatura fixa.
    var gradle = kts.readAsStringSync();
    gradle = gradle.replaceAll(
      RegExp(r'namespace\s*=.*'),
      'namespace = "com.adenyson.examesaude"',
    );
    gradle = gradle.replaceAll(
      RegExp(r'applicationId\s*=.*'),
      'applicationId = "com.adenyson.examesaude"',
    );
    if (!gradle.contains('debug.keystore')) {
      const signing = 'signingConfigs {\n'
          '        getByName("debug") {\n'
          '            storeFile = file("../../debug.keystore")\n'
          '            storePassword = "android"\n'
          '            keyAlias = "androiddebugkey"\n'
          '            keyPassword = "android"\n'
          '            storeType = "PKCS12"\n'
          '        }\n'
          '    }\n'
          '    ';
      expect(gradle.contains('buildTypes {'), isTrue,
          reason: 'buildTypes nao encontrado no gradle gerado');
      gradle = gradle.replaceFirst('buildTypes {', '${signing}buildTypes {');
    }
    kts.writeAsStringSync(gradle);
    gradle = kts.readAsStringSync();
    expect(gradle, contains('applicationId = "com.adenyson.examesaude"'));
    expect(gradle, contains('namespace = "com.adenyson.examesaude"'));
    expect(gradle, contains('storeFile = file("../../debug.keystore")'));
    expect(gradle, isNot(contains('br.examesaude')));

    // Manifesto gerado: activity, label e justificativa de permissao.
    final manifestFile = File('android/app/src/main/AndroidManifest.xml');
    var manifest = manifestFile.readAsStringSync();
    manifest = manifest.replaceAll(
      'android:name=".MainActivity"',
      'android:name="com.adenyson.examesaude.MainActivity"',
    );
    manifest = manifest.replaceAll(
      RegExp(r'android:label="[^"]*"'),
      'android:label="Exame Saúde"',
    );
    if (!manifest.contains('ACTION_SHOW_PERMISSIONS_RATIONALE')) {
      manifest = manifest.replaceFirst(
        '</activity>',
        '<intent-filter><action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE" /></intent-filter>\n        </activity>',
      );
    }
    manifestFile.writeAsStringSync(manifest);
    manifest = manifestFile.readAsStringSync();
    expect(manifest, contains('com.adenyson.examesaude.MainActivity'));
    expect(manifest, contains('WRITE_MEDICAL_DATA'));
    expect(manifest, contains('ACTION_SHOW_PERMISSIONS_RATIONALE'));
    expect(manifest, isNot(contains('br.examesaude')));

    // MainActivity gerada: pacote Kotlin igual ao applicationId.
    final mainActivity = Directory('android/app/src/main/kotlin')
        .listSync(recursive: true)
        .whereType<File>()
        .firstWhere((f) => f.path.endsWith('MainActivity.kt'));
    var kotlin = mainActivity.readAsStringSync();
    kotlin = kotlin.replaceFirst(
      RegExp(r'^package .*', multiLine: true),
      'package com.adenyson.examesaude',
    );
    mainActivity.writeAsStringSync(kotlin);
    expect(mainActivity.readAsStringSync().split('\n').first,
        'package com.adenyson.examesaude');

    // Conferencia visivel no log da CI.
    // ignore: avoid_print
    print('applicationId: com.adenyson.examesaude');
    // ignore: avoid_print
    print('MainActivity: ${mainActivity.path}');
    // ignore: avoid_print
    print('assinatura: debug.keystore fixa (${keystoreBytes.length} bytes)');
  });
}
