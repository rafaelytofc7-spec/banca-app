import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ota_update/ota_update.dart';

import 'recarregar.dart' as rec;

/// Escolhe o arquivo certo da nova versão para este aparelho.
/// [linha] é a linha de v3_app_versao; `arquivos` = {abi: {url, sha256}, 'universal': {...}, 'pagina': url}.
Map<String, String?> escolherArquivo(Map<String, dynamic>? linha, String? abi) {
  final arq = linha?['arquivos'];
  if (arq is Map) {
    for (final k in [?abi, 'universal']) {
      final a = arq[k];
      if (a is Map && a['url'] is String) return {'url': a['url'] as String, 'sha256': a['sha256'] as String?, 'abi': k};
    }
  }
  final u = linha?['url'];
  return {'url': u is String ? u : null, 'sha256': null, 'abi': 'universal'};
}

String? paginaDaVersao(Map<String, dynamic>? linha) {
  final arq = linha?['arquivos'];
  if (arq is Map && arq['pagina'] is String) return arq['pagina'] as String;
  return linha?['url'] as String?;
}

enum EstadoAtualizacao { parado, baixando, instalando, erro }

/// Baixa o APK dentro do app (com progresso e conferência SHA-256) e abre o instalador do Android.
class Atualizador extends ChangeNotifier {
  EstadoAtualizacao estado = EstadoAtualizacao.parado;
  int progresso = 0;
  String? erro;
  StreamSubscription<OtaEvent>? _sub;

  bool get ocupado => estado == EstadoAtualizacao.baixando;

  Future<void> atualizar(Map<String, dynamic>? linha, {bool usarUniversal = false}) async {
    if (ocupado) return;
    estado = EstadoAtualizacao.baixando;
    progresso = 0;
    erro = null;
    notifyListeners();
    try {
      final ota = OtaUpdate();
      final abi = usarUniversal ? null : await ota.getAbi();
      final a = escolherArquivo(linha, abi);
      final url = a['url'];
      if (url == null) throw Exception('sem_url');
      await _sub?.cancel();
      _sub = ota
          .execute(url, destinationFilename: 'banca-${linha?['atual'] ?? 'nova'}.apk', sha256checksum: a['sha256'])
          .listen((ev) {
        switch (ev.status) {
          case OtaStatus.DOWNLOADING:
            progresso = int.tryParse(ev.value ?? '') ?? progresso;
            estado = EstadoAtualizacao.baixando;
          case OtaStatus.INSTALLING:
          case OtaStatus.INSTALLATION_DONE:
            progresso = 100;
            estado = EstadoAtualizacao.instalando;
          case OtaStatus.CANCELED:
            estado = EstadoAtualizacao.parado;
          case OtaStatus.CHECKSUM_ERROR:
            estado = EstadoAtualizacao.erro;
            erro = 'O download veio incompleto ou corrompido. Tente de novo (de preferência no Wi-Fi).';
          case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
            estado = EstadoAtualizacao.erro;
            erro = 'O Android não deixou o Banca instalar atualizações. Toque em "Atualizar agora" de novo e, na tela que abrir, ligue "Permitir desta fonte".';
          case OtaStatus.ALREADY_RUNNING_ERROR:
            estado = EstadoAtualizacao.baixando;
          default:
            estado = EstadoAtualizacao.erro;
            erro = 'Não deu para baixar (${ev.status.name.toLowerCase()}${ev.value != null ? ': ${ev.value}' : ''}). Tente de novo ou use o link abaixo.';
        }
        notifyListeners();
      }, onError: (Object e) {
        estado = EstadoAtualizacao.erro;
        erro = 'Não deu para baixar: $e';
        notifyListeners();
      });
    } catch (e) {
      estado = EstadoAtualizacao.erro;
      erro = 'Não deu para baixar: $e';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

/// Web: recarrega a página buscando a versão nova (sem cache). false = já tentou há pouco.
Future<bool> recarregarNovaVersao(int alvo, {bool forcar = false}) => kIsWeb ? rec.recarregarNovaVersao(alvo, forcar: forcar) : Future.value(false);
