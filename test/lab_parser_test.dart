import 'package:exame_saude/lab_parser.dart';
import 'package:flutter_test/flutter_test.dart';

// Texto SINTÉTICO e anonimizado, no formato de laudo brasileiro.
// Nenhum dado real de pessoa alguma.
const laudoSintetico = '''
HEMOGRAMA COMPLETO
Hemácias 4,90 x10^6/uL 4,3 - 5,7
Hemoglobina 14,2 g/dL 13,5 - 17,5
Hematócrito 42 % 39 - 50
Leucócitos 6.100 /uL 3.500 - 10.500
Linfócitos 2.400 /uL 900 - 2.900
Plaquetas 250 x10^3/uL 150 - 450
HEMOGLOBINA GLICADA-HBA1C
Resultado 5,6 % De 4,20 a 5,7 %
UREIA 28 mg/dL 13 a 43
CREATININA 0,95 mg/dL 0,70 - 1,20
ÁCIDO ÚRICO 5,9 mg/dL Homens: 3,7 a 7,7
TGO 22 U/L Adultos: 11 a 34
TGP 30 U/L Adultos: 11 a 34
COLESTEROL TOTAL 190 mg/dL Adultos: <190
COLESTEROL-HDL 55 mg/dL Superior a 40
COLESTEROL-LDL 110,5 mg/dL
TRIGLICERÍDEOS 120 mg/dL Adultos: <150
T4 LIVRE 1,10 ng/dL 0,70 a 1,48
TSH 2,10 uUI/mL Adultos: 0,35 a 4,94
CPK 130 U/L 30 a 200
URINA I
DENSIDADE 1018
pH 6,0
PROTEÍNA INDETECTÁVEL
GLICOSE NEGATIVO
NITRITO NEGATIVO
HEMOGLOBINA AUSENTE
''';

void main() {
  test('separa os principais resultados do laudo', () {
    final results = parseLabReport(laudoSintetico);
    final byName = {for (final r in results) r.name: r};

    expect(byName['Hemoglobina']?.value, 14.2);
    expect(byName['Hemoglobina glicada (HbA1c)']?.value, 5.6);
    expect(byName['Leucócitos']?.value, 6100);
    expect(byName['Creatinina']?.value, 0.95);
    expect(byName['Colesterol total']?.value, 190);
    expect(byName['Colesterol HDL']?.value, 55);
    expect(byName['Colesterol LDL']?.value, 110.5);
    expect(byName['Triglicerídeos']?.value, 120);
    expect(byName['TSH']?.value, 2.10);
    expect(byName['Urina - proteína']?.valueText?.toLowerCase(),
        contains('indetect'));
    expect(byName['Urina - nitrito']?.valueText?.toLowerCase(), 'negativo');
  });

  test('não confunde HbA1c com glicose', () {
    final results = parseLabReport(laudoSintetico);
    expect(results.where((r) => r.name == 'Glicose'), isEmpty);
  });
}
