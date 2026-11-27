import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Baixa de novo (sem cache) os arquivos do app e recarrega a página.
/// Não repete mais de uma vez a cada 2 minutos para a mesma versão (evita laço se o site ainda não atualizou).
Future<bool> recarregarNovaVersao(int alvo, {bool forcar = false}) async {
  final chave = 'banca_recarga_$alvo';
  final s = web.window.sessionStorage;
  final ult = int.tryParse(s.getItem(chave) ?? '') ?? 0;
  final agora = DateTime.now().millisecondsSinceEpoch;
  if (!forcar && agora - ult < 120000) return false;
  s.setItem(chave, '$agora');
  for (final f in ['index.html', 'flutter_bootstrap.js', 'main.dart.js', 'version.json']) {
    try {
      await web.window.fetch(f.toJS, web.RequestInit(cache: 'reload')).toDart;
    } catch (_) {}
  }
  web.window.location.reload();
  return true;
}
