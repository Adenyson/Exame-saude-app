/// Parser em português de laudos laboratoriais brasileiros.
///
/// Recebe o texto extraído do PDF e separa os resultados conhecidos:
/// hemograma, hemoglobina glicada, ureia/creatinina, ácido úrico,
/// TGO/TGP, colesterol total/HDL/LDL, triglicerídeos, T4 livre, TSH,
/// CPK e urina básica.
///
/// Tolerante a vírgula decimal, ponto de milhar e quebras de linha do PDF.
/// Não faz diagnóstico: só separa nome, valor, unidade e referência.
library;

class LabResult {
  LabResult({
    required this.name,
    this.value,
    this.valueText,
    this.unit = '',
    this.refMin,
    this.refMax,
    this.included = true,
  });

  /// Nome canônico, ex.: "Colesterol LDL".
  final String name;

  /// Valor numérico, quando houver. Editável na revisão.
  double? value;

  /// Valor qualitativo (urina), ex.: "Negativo", "Indetectável".
  String? valueText;

  String unit;
  double? refMin;
  double? refMax;

  /// Checkbox da tela de revisão.
  bool included;

  String get displayValue =>
      valueText ?? (value == null ? '' : _fmt(value!));

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Map<String, dynamic> toJson() => {
        'name': name,
        'value': value,
        'valueText': valueText,
        'unit': unit,
        'refMin': refMin,
        'refMax': refMax,
      };
}

class _Analyte {
  const _Analyte(this.name, this.aliases, this.defaultUnit);
  final String name;
  final List<String> aliases; // regex, sem acento opcional
  final String defaultUnit;
}

// Ordem importa: mais específicos primeiro (LDL/HDL antes de colesterol,
// hemoglobina glicada antes de hemoglobina).
const _analytes = <_Analyte>[
  _Analyte('Hemoglobina glicada (HbA1c)',
      [r'hemoglobina\s+glicada(?:\s*[-–]?\s*hba1c)?', r'hba1c'], '%'),
  _Analyte('Colesterol LDL',
      [r'colesterol\s*[-–]?\s*ldl', r'\bldl(?:\s*[-–]?\s*colesterol)?\b'],
      'mg/dL'),
  _Analyte('Colesterol HDL',
      [r'colesterol\s*[-–]?\s*hdl', r'\bhdl(?:\s*[-–]?\s*colesterol)?\b'],
      'mg/dL'),
  _Analyte('Colesterol total', [r'colesterol\s+total'], 'mg/dL'),
  _Analyte('Triglicerídeos', [r'triglicer[ií]deos?'], 'mg/dL'),
  _Analyte('Hemácias', [r'hem[aá]cias', r'gl[oó]bulos\s+vermelhos'], 'x10^6/uL'),
  _Analyte('Hemoglobina', [r'hemoglobina(?!\s+glicada)'], 'g/dL'),
  _Analyte('Hematócrito', [r'hemat[oó]crito'], '%'),
  _Analyte('VCM', [r'\bvcm\b'], 'fL'),
  _Analyte('HCM', [r'\bhcm\b'], 'pg'),
  _Analyte('CHCM', [r'\bchcm\b'], 'g/dL'),
  _Analyte('RDW', [r'\brdw\b'], '%'),
  _Analyte('Leucócitos', [r'leuc[oó]citos'], '/uL'),
  _Analyte('Neutrófilos', [r'neutr[oó]filos'], '/uL'),
  _Analyte('Eosinófilos', [r'eosin[oó]filos'], '/uL'),
  _Analyte('Basófilos', [r'bas[oó]filos'], '/uL'),
  _Analyte('Linfócitos', [r'linf[oó]citos'], '/uL'),
  _Analyte('Monócitos', [r'mon[oó]citos'], '/uL'),
  _Analyte('Plaquetas', [r'plaquetas'], 'x10^3/uL'),
  _Analyte('CPK', [r'\bcpk\b', r'creatino[-\s]?fosfoquinase'], 'U/L'),
  _Analyte('Ureia', [r'ureia'], 'mg/dL'),
  _Analyte('Creatinina', [r'creatinina'], 'mg/dL'),
  _Analyte('Ácido úrico', [r'[aá]cido\s+[uú]rico'], 'mg/dL'),
  _Analyte('TGO (AST)',
      [r'\btgo\b', r'transaminase\s+glut[aâ]mico\s+oxalac[eé]tica'], 'U/L'),
  _Analyte('TGP (ALT)',
      [r'\btgp\b', r'transaminase\s+glut[aâ]mico\s+pir[uú]vica'], 'U/L'),
  _Analyte('T4 livre', [r't4\s+livre'], 'ng/dL'),
  _Analyte('TSH', [r'\btsh\b', r'horm[oô]nio\s+tireoestimulante'], 'uUI/mL'),
  _Analyte('Glicose', [r'glicose(?!\s+m[eé]dia)', r'glicemia'], 'mg/dL'),
];

const _urineQualitative = <String, List<String>>{
  'Urina - proteína': [r'prote[ií]na'],
  'Urina - glicose': [r'glicose'],
  'Urina - nitrito': [r'nitrito'],
  'Urina - hemoglobina': [r'hemoglobina'],
  'Urina - corpos cetônicos': [r'corpos\s+cet[oô]nicos'],
  'Urina - bilirrubina': [r'bilirrubina'],
};

final _numberRe = RegExp(r'-?\d{1,3}(?:\.\d{3})+(?:,\d+)?|-?\d+(?:[.,]\d+)?');
final _unitRe = RegExp(
    r'(x10\^?[36]/uL|mg/dL|g/dL|ng/dL|uUI/mL|µUI/mL|U/L|fL|pg|%|/uL)',
    caseSensitive: false);
final _rangeRe = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(?:a|-|–)\s*(\d+(?:[.,]\d+)?)');
final _ltRe = RegExp(r'<\s*(\d+(?:[.,]\d+)?)');
final _gtRe = RegExp(r'>\s*(\d+(?:[.,]\d+)?)');

double? _parseNumber(String raw) {
  var s = raw.trim();
  // 6.330 -> 6330 ; 104,9 -> 104.9 ; 1.07 -> 1.07
  if (RegExp(r'^-?\d{1,3}(\.\d{3})+(,\d+)?$').hasMatch(s)) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else {
    s = s.replaceAll(',', '.');
  }
  return double.tryParse(s);
}

/// Separa os resultados do texto do laudo.
List<LabResult> parseLabReport(String rawText) {
  // Quebras de linha do PDF viram espaço; espaços múltiplos colapsam.
  final text = rawText.replaceAll(RegExp(r'\s+'), ' ');
  final lower = text.toLowerCase();
  final results = <LabResult>[];
  final seen = <String>{};

  for (final analyte in _analytes) {
    if (seen.contains(analyte.name)) continue;
    // Glicemia é do sangue: não procurar na seção de urina.
    final searchText = analyte.name == 'Glicose' && lower.contains('urina')
        ? text.substring(0, lower.indexOf('urina'))
        : text;
    for (final alias in analyte.aliases) {
      final aliasRe = RegExp(alias, caseSensitive: false);
      final match = aliasRe.firstMatch(searchText);
      if (match == null) continue;
      // Valor: primeiro número depois do nome, numa janela curta.
      final windowStart = match.end;
      final windowEnd =
          (windowStart + 60).clamp(0, text.length);
      final window = text.substring(windowStart, windowEnd);
      final numMatch = _numberRe.firstMatch(window);
      if (numMatch == null) continue;
      final value = _parseNumber(numMatch.group(0)!);
      if (value == null) continue;

      // Unidade logo depois do valor, se houver; senão a padrão.
      var unit = analyte.defaultUnit;
      final afterValue = window.substring(numMatch.end);
      final unitMatch = _unitRe.firstMatch(
          afterValue.substring(0, afterValue.length.clamp(0, 20)));
      if (unitMatch != null) unit = unitMatch.group(0)!;

      // Referência: faixa "a - b", "< x" ou "> x" depois do valor.
      double? refMin, refMax;
      final refWindow = text.substring(
        windowStart + numMatch.end,
        (windowStart + numMatch.end + 120).clamp(0, text.length),
      );
      final range = _rangeRe.firstMatch(refWindow);
      if (range != null) {
        refMin = _parseNumber(range.group(1)!);
        refMax = _parseNumber(range.group(2)!);
        // Faixa invertida ou igual ao valor costuma ser ruído de layout.
        if (refMin != null && refMax != null && refMin > refMax) {
          refMin = refMax = null;
        }
      } else {
        final lt = _ltRe.firstMatch(refWindow);
        final gt = _gtRe.firstMatch(refWindow);
        if (lt != null) refMax = _parseNumber(lt.group(1)!);
        if (gt != null) refMin = _parseNumber(gt.group(1)!);
      }

      results.add(LabResult(
        name: analyte.name,
        value: value,
        unit: unit,
        refMin: refMin,
        refMax: refMax,
      ));
      seen.add(analyte.name);
      break;
    }
  }

  // Urina qualitativa: só na seção de urina, para não confundir com sangue.
  final urineIndex = lower.indexOf('urina');
  if (urineIndex >= 0) {
    final urine = text.substring(urineIndex);
    for (final entry in _urineQualitative.entries) {
      if (seen.contains(entry.key)) continue;
      for (final alias in entry.value) {
        final m = RegExp(
          '$alias\\s*[:\\-]?\\s*(indetect[aá]vel|negativo|ausente|positivo|presente|tra[çc]os)',
          caseSensitive: false,
        ).firstMatch(urine);
        if (m == null) continue;
        results.add(LabResult(name: entry.key, valueText: m.group(1)));
        seen.add(entry.key);
        break;
      }
    }
    // Densidade e pH da urina.
    final density = RegExp(r'densidade\s*[:\-]?\s*(1[.,]?\d{3})',
            caseSensitive: false)
        .firstMatch(urine);
    if (density != null) {
      results.add(LabResult(
          name: 'Urina - densidade',
          value: _parseNumber(density.group(1)!.replaceAll('.', ''))));
    }
    final ph = RegExp(r'\bph\s*[:\-]?\s*(\d+(?:[.,]\d+)?)',
            caseSensitive: false)
        .firstMatch(urine);
    if (ph != null) {
      results.add(
          LabResult(name: 'Urina - pH', value: _parseNumber(ph.group(1)!)));
    }
  }

  return results;
}
