import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'tema.dart';

bool get temCamera => kIsWeb || defaultTargetPlatform == TargetPlatform.android;

/// Lê código de barras/QR pela câmera (celular e navegador). No Windows, digita ou usa leitor USB.
Future<String?> lerCodigo(BuildContext context, {String tituloTela = 'Ler código'}) async {
  if (!temCamera) return digitarCodigo(context, tituloTela);
  return Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => _TelaLeitor(tituloTela)));
}

Future<String?> digitarCodigo(BuildContext context, String tituloTela) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(tituloTela, style: titulo(20)),
      content: TextField(
        key: const Key('digitar-codigo'),
        controller: c,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Leia com o leitor USB ou digite'),
        onSubmitted: (v) => Navigator.pop(d, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim().isEmpty ? null : c.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

class _TelaLeitor extends StatefulWidget {
  const _TelaLeitor(this.tituloTela);
  final String tituloTela;
  @override
  State<_TelaLeitor> createState() => _TelaLeitorState();
}

class _TelaLeitorState extends State<_TelaLeitor> {
  final ctrl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, formats: const [BarcodeFormat.all]);
  bool lido = false;

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: Text(widget.tituloTela), actions: [
          IconButton(icon: const Icon(Icons.flash_on), onPressed: () => ctrl.toggleTorch()),
          IconButton(icon: const Icon(Icons.keyboard), onPressed: () async {
            final v = await digitarCodigo(context, 'Digitar código');
            if (v != null && context.mounted) Navigator.pop(context, v);
          }),
        ]),
        body: Stack(children: [
          MobileScanner(
            controller: ctrl,
            onDetect: (cap) {
              final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              if (v == null || lido) return;
              lido = true;
              Navigator.pop(context, v.trim());
            },
            errorBuilder: (c, e) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Não deu para abrir a câmera (${e.errorCode.name}). Use o teclado (ícone acima).', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
              ),
            ),
          ),
          Center(child: Container(width: 260, height: 160, decoration: BoxDecoration(border: Border.all(color: Cores.lima, width: 3), borderRadius: BorderRadius.circular(20)))),
        ]),
      );
}
