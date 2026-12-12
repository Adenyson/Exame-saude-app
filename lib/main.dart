import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'health_writer.dart';
import 'lab_parser.dart';

void main() => runApp(const ExameSaudeApp());

class ExameSaudeApp extends StatelessWidget {
  const ExameSaudeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Exame Saúde',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<LabResult> _results = [];
  String _status = 'Escolha o PDF do laudo para começar. '
      'Tudo é analisado no aparelho, sem rede.';
  bool _busy = false;

  Future<void> _pickPdf() async {
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      final path = picked?.files.single.path;
      if (path == null) {
        setState(() => _status = 'Nenhum PDF escolhido.');
        return;
      }
      final bytes = await File(path).readAsBytes();
      final document = PdfDocument(inputBytes: bytes);
      final text = PdfTextExtractor(document).extractText();
      document.dispose();
      final results = parseLabReport(text);
      setState(() {
        _results = results;
        _status = results.isEmpty
            ? 'Não reconheci resultados neste PDF. '
                'Ele pode ser uma foto/scan sem texto.'
            : '${results.length} resultados separados. '
                'Revise, desmarque o que não quiser e importe.';
      });
    } catch (e) {
      setState(() => _status = 'Não consegui ler o PDF: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    final message = await HealthWriter.importResults(_results);
    setState(() {
      _status = message;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exame Saúde')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(_status),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _pickPdf,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Escolher PDF do laudo'),
                ),
                if (_results.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _busy ? null : _import,
                    icon: const Icon(Icons.favorite),
                    label: const Text('Importar para o app de saúde'),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: _results.length,
              itemBuilder: (context, i) {
                final r = _results[i];
                final ref = (r.refMin != null || r.refMax != null)
                    ? '  (ref. ${r.refMin ?? ''}–${r.refMax ?? ''} ${r.unit})'
                    : '';
                return ListTile(
                  leading: Checkbox(
                    value: r.included,
                    onChanged: (v) =>
                        setState(() => r.included = v ?? true),
                  ),
                  title: Text(r.name),
                  subtitle: Text(ref.trim()),
                  trailing: SizedBox(
                    width: 130,
                    child: r.valueText != null
                        ? Text(r.valueText!, textAlign: TextAlign.end)
                        : TextFormField(
                            initialValue: r.displayValue,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            textAlign: TextAlign.end,
                            decoration: InputDecoration(
                              suffixText: r.unit,
                              isDense: true,
                            ),
                            onChanged: (v) => r.value =
                                double.tryParse(v.replaceAll(',', '.')),
                          ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
