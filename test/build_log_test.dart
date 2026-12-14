import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Temporário: roda a compilação do APK dentro do passo de testes para
// expor as linhas de erro como anotações do GitHub Actions, já que o
// log completo do passo de compilação não é acessível sem login.
void main() {
  test('compilar APK e expor erros', () async {
    final result = await Process.run(
      'flutter',
      ['build', 'apk', '--debug'],
      runInShell: true,
    );
    final out = '${result.stdout}\n${result.stderr}';
    final pattern = RegExp(
      r'error:|e: file|FAILURE:|What went wrong|Could not|Unresolved|Execution failed',
    );
    for (final line in out.split('\n')) {
      if (pattern.hasMatch(line)) {
        // ignore: avoid_print
        print('::error::${line.trim()}');
      }
    }
    expect(result.exitCode, 0, reason: out.split('\n').take(50).join('\n'));
  }, timeout: const Timeout(Duration(minutes: 15)));
}
