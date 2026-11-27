import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';
import 'banco.dart';
import 'contas.dart';
import 'calc.dart';
import 'config.dart';
import 'util.dart';

enum Fase { iniciando, precisaCodigo, pronto, bloqueadoVersao, aparelhoBloqueado }

/// Situação da conferência automática (aparelho × servidor).
class Vigia {
  String? em, okEm, erro;
  int faltandoServidor = 0, faltandoAparelho = 0;
  bool rodando = false;
  Linha toJson() => {'em': em, 'okEm': okEm, 'faltandoServidor': faltandoServidor, 'faltandoAparelho': faltandoAparelho};
  void lerJson(Linha j) {
    em = j['em'];
    okEm = j['okEm'];
    faltandoServidor = (j['faltandoServidor'] ?? 0) as int;
    faltandoAparelho = (j['faltandoAparelho'] ?? 0) as int;
  }
}

typedef Chave = String Function(Linha r);

/// Tabelas copiadas para o aparelho e a chave de cada linha.
final Map<String, Chave> tabelas = {
  'v3_produtos': (r) => '${r['id']}',
  'v3_produto_codigos': (r) => '${r['codigo']}',
  'v3_produto_custos': (r) => '${r['produto_id']}',
  'v3_fornecedores': (r) => '${r['id']}',
  'v3_vendas': (r) => '${r['id']}',
  'v3_venda_itens': (r) => '${r['id']}',
  'v3_entradas': (r) => '${r['id']}',
  'v3_entrada_itens': (r) => '${r['id']}',
  'v3_aparelhos': (r) => '${r['uid']}',
  'v3_encomendas': (r) => '${r['id']}',
  'v3_encomenda_itens': (r) => '${r['id']}',
  'v3_precos_diarios': (r) => '${r['dia']}|${r['produto_id']}|${r['fornecedor_id']}',
  'v3_promocoes_sugeridas': (r) => '${r['dia']}|${r['produto_id']}',
  'v3_relatorios_diarios': (r) => '${r['dia']}',
  'v3_configuracao': (r) => '${r['loja_id']}',
};

/// Motor do app: cópia local + fila de envio + tempo real + vigia da sincronização.
/// Mesmo comportamento do app v3 (React), na mesma base Supabase.
class Loja extends ChangeNotifier {
  Loja({required this.db, required this.cliente, String? loja, String? plataforma, int? versaoCode, String? chaveVersao})
      : loja = loja ?? Config.loja,
        plataforma = plataforma ?? Config.plataforma,
        versaoCode = versaoCode ?? Config.versaoCode,
        chaveVersao = chaveVersao ?? Config.chaveVersao;

  final Banco db;

  /// Histórico da calculadora/troco: só neste aparelho (prefs locais), apaga cada item em 10 min.
  late final HistoricoCalc historicoCalc = HistoricoCalc(ler: () => db.pref('calc_historico'), gravar: (s) => db.definirPref('calc_historico', s));
  final SupabaseClient cliente;
  final String loja, plataforma, chaveVersao;
  final int versaoCode;

  Fase fase = Fase.iniciando;
  String? uid, papel;
  String meuNome = '';
  final Map<String, Map<String, Linha>> col = {for (final t in tabelas.keys) t: <String, Linha>{}};
  Map<String, Linha> versao = {};
  List<Linha> fila = [];
  bool online = true, tempoReal = false, enviando = false;
  String? ultimoErro, erroEntrada, ultimaSync;
  String operador = '';
  List<String> operadoresRecentes = [];
  final Vigia vigia = Vigia();
  Map<String, Linha> diario = {};
  bool entrouAntes = false;

  /// Só para testes: faz de conta que não há internet para enviar.
  bool simularOffline = false;

  bool get admin => papel == 'admin';
  Map<String, Linha> get produtos => col['v3_produtos']!;
  Map<String, Linha> get codigos => col['v3_produto_codigos']!;
  Map<String, Linha> get custos => col['v3_produto_custos']!;
  Map<String, Linha> get fornecedores => col['v3_fornecedores']!;
  Map<String, Linha> get vendas => col['v3_vendas']!;
  Map<String, Linha> get itens => col['v3_venda_itens']!;
  Map<String, Linha> get entradas => col['v3_entradas']!;
  Map<String, Linha> get entradaItens => col['v3_entrada_itens']!;
  Map<String, Linha> get aparelhos => col['v3_aparelhos']!;
  Map<String, Linha> get encomendas => col['v3_encomendas']!;
  Map<String, Linha> get encItens => col['v3_encomenda_itens']!;
  Map<String, Linha> get precosDiarios => col['v3_precos_diarios']!;
  Map<String, Linha> get promocoes => col['v3_promocoes_sugeridas']!;
  Map<String, Linha> get relatorios => col['v3_relatorios_diarios']!;
  Linha? get config => col['v3_configuracao']![loja];
  double get margemPadraoLoja => n(config?['margem_padrao']) ?? margemPadrao;
  String get arredondamento => (config?['arredondamento'] as String?) ?? '49_99';
  String get modoMargem => (config?['modo_margem'] as String?) ?? 'venda';

  // ---------- gravação local ----------
  final Map<String, Map<String, Linha?>> _sujo = {};
  final Set<String> _mudouDurante = {};
  bool _carregando = false;
  Timer? _tGravar;
  final List<Timer> _timers = [];
  bool _fechado = false;

  void _put(String t, String k, Linha row) {
    col[t]![k] = row;
    (_sujo[t] ??= {})[k] = row;
    if (_carregando) _mudouDurante.add('$t|$k');
  }

  void _del(String t, String k) {
    col[t]!.remove(k);
    (_sujo[t] ??= {})[k] = null;
    if (_carregando) _mudouDurante.add('$t|$k');
  }

  void _mudar() {
    if (_fechado) return;
    notifyListeners();
    _tGravar?.cancel();
    _tGravar = Timer(const Duration(milliseconds: 300), () => unawaited(gravarAgora()));
  }

  Future<void> gravarAgora() async {
    final s = Map<String, Map<String, Linha?>>.from(_sujo.map((k, v) => MapEntry(k, Map<String, Linha?>.from(v))));
    _sujo.clear();
    await db.gravarLinhas(s);
    await db.definirPref('estado', jsonEncode({'uid': uid, 'papel': papel, 'meuNome': meuNome, 'ultimaSync': ultimaSync, 'vigia': vigia.toJson()}));
  }

  Future<void> _gravarFila() => db.gravarFila(fila);

  // ---------- início ----------
  bool _iniciado = false;
  Future<void> iniciar({bool timers = true}) async {
    if (!_iniciado) {
      _iniciado = true;
      final linhas = await db.lerLinhas();
      for (final e in linhas.entries) {
        if (col.containsKey(e.key)) col[e.key]!.addAll(e.value);
      }
      fila = await db.lerFila();
      final limite = DateTime.now().toUtc().subtract(const Duration(days: 40)).toIso8601String();
      await db.limparDiario(limite);
      diario = await db.lerDiario();
      operador = await db.pref('operador') ?? '';
      unawaited(historicoCalc.carregar()); // apaga o que já passou de 10 min
      operadoresRecentes = List<String>.from(jsonDecode(await db.pref('operadores') ?? '[]'));
      entrouAntes = await db.pref('entrou') == '1';
      final est = await db.pref('estado');
      if (est != null) {
        final j = jsonDecode(est) as Linha;
        uid = j['uid'];
        papel = j['papel'];
        meuNome = j['meuNome'] ?? '';
        ultimaSync = j['ultimaSync'];
        if (j['vigia'] is Map) vigia.lerJson(Linha.from(j['vigia']));
      }
      notifyListeners();
      if (timers) {
        _timers.add(Timer.periodic(const Duration(seconds: 20), (_) {
          if (fila.any((o) => o['erro'] == null)) unawaited(enviarFila());
        }));
        _timers.add(Timer.periodic(const Duration(minutes: 15), (_) => unawaited(checarVersao())));
        _timers.add(Timer.periodic(const Duration(minutes: 2), (_) => unawaited(vigiar())));
        _timers.add(Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners()));
      }
    }
    await entrar();
  }

  @override
  void dispose() {
    _fechado = true;
    for (final t in _timers) {
      t.cancel();
    }
    _tGravar?.cancel();
    _tReconectar?.cancel();
    final c = _canal;
    _canal = null;
    if (c != null) unawaited(cliente.removeChannel(c));
    super.dispose();
  }

  static String msgErro(Object? e) {
    if (e == null) return 'erro';
    if (e is PostgrestException) return e.message;
    if (e is AuthException) return e.message;
    return e.toString();
  }

  static bool ehErroDeRede(Object? e) {
    if (e is AuthRetryableFetchException) return true;
    return RegExp(r'SocketException|ClientException|Failed host lookup|Connection (refused|reset|closed)|network|XMLHttpRequest|TimeoutException|timed out|Failed to fetch|fetch|JWT|sem_login|\b50[234]\b|offline',
            caseSensitive: false)
        .hasMatch(msgErro(e));
  }

  Future<void> entrar([String? codigo]) async {
    try {
      await checarVersao();
      if (fase == Fase.bloqueadoVersao) return;
      var sessao = cliente.auth.currentSession;
      if (sessao == null) {
        try {
          final r = await cliente.auth.signInAnonymously();
          sessao = r.session;
        } on AuthException catch (e) {
          if (RegExp('rate limit', caseSensitive: false).hasMatch(e.message) || e.statusCode == '429') {
            _tReconectar?.cancel();
            _tReconectar = Timer(const Duration(seconds: 60), () => unawaited(entrar(codigo)));
            fase = entrouAntes ? Fase.pronto : Fase.precisaCodigo;
            erroEntrada = 'Muitos aparelhos entrando por esta internet agora. Tentando de novo em 1 minuto…';
            _mudar();
            return;
          }
          rethrow;
        }
      }
      uid = sessao?.user.id;
      final nomePadrao = await db.pref('nome') ?? (plataforma == 'android' ? 'Celular' : 'Computador');
      dynamic data;
      try {
        data = await cliente.rpc('v3_entrar', params: {
          'p_loja': loja,
          'p_codigo': (codigo != null && codigo.trim().isNotEmpty) ? codigo.trim() : null,
          'p_nome': nomePadrao,
          'p_plataforma': plataforma,
          'p_versao': versaoCode,
        });
      } on PostgrestException catch (e) {
        final m = e.message;
        if (RegExp('codigo_invalido|sem_acesso').hasMatch(m)) {
          fase = Fase.precisaCodigo;
          erroEntrada = codigo != null ? 'Código inválido ou vencido.' : null;
          _mudar();
          return;
        }
        if (m.contains('bloqueado')) {
          fase = Fase.aparelhoBloqueado;
          _mudar();
          return;
        }
        if (m.contains('muitas_tentativas')) {
          fase = entrouAntes && papel != null ? fase : Fase.precisaCodigo;
          erroEntrada = 'Muitas tentativas. Espere 10 minutos.';
          _mudar();
          return;
        }
        rethrow;
      }
      final r = Linha.from(data as Map);
      if (r['papel'] == null) {
        fase = Fase.precisaCodigo;
        erroEntrada = codigo != null ? 'Código inválido ou vencido.' : null;
        _mudar();
        return;
      }
      await db.definirPref('entrou', '1');
      entrouAntes = true;
      fase = Fase.pronto;
      papel = r['papel'];
      meuNome = r['nome'] ?? meuNome;
      erroEntrada = r['erro'] != null ? 'Código inválido ou vencido.' : null;
      online = true;
      _mudar();
      await carregar();
      await assinar();
      unawaited(enviarFila().then((_) => vigiar()));
    } catch (e) {
      if (entrouAntes) {
        fase = Fase.pronto;
        online = false;
        ultimoErro = ehErroDeRede(e) ? null : msgErro(e);
        _mudar();
        _tReconectar?.cancel();
        _tReconectar = Timer(const Duration(seconds: 8), () => unawaited(reconectar()));
      } else {
        fase = Fase.precisaCodigo;
        erroEntrada = ehErroDeRede(e) ? 'Sem internet. Conecte para ligar o aparelho pela primeira vez.' : msgErro(e);
        _mudar();
      }
    }
  }

  /// Código de convite (QR) ou de recuperação. Devolve a mensagem de erro, ou null se deu certo.
  Future<String?> usarCodigo(String codigo) async {
    final antes = papel;
    await entrar(codigo.trim());
    if (erroEntrada != null) return erroEntrada;
    if (fase == Fase.pronto && antes == 'caixa' && papel == 'caixa') return 'Código inválido ou vencido.';
    return null;
  }

  /// Pode mandar a fila: pronto, ou travado por versão num aparelho que já tinha entrado.
  bool get podeEnviar => fase == Fase.pronto || (fase == Fase.bloqueadoVersao && entrouAntes);

  /// Registros deste aparelho que ainda vão subir (os recusados pelo servidor ficam de fora).
  int get pendentesEnvio => fila.where((o) => o['erro'] == null).length;

  /// Versão exigida é maior que a deste app.
  Linha? get versaoExigida => versao[chaveVersao];

  Future<void> checarVersao() async {
    try {
      final data = await cliente.from('v3_app_versao').select();
      versao = {for (final v in data) '${v['plataforma']}': Linha.from(v)};
      final v = versao[chaveVersao];
      if (v != null && (v['minima'] as num) > versaoCode) {
        fase = Fase.bloqueadoVersao;
        _mudar();
        // Antes de travar de vez: o que está na fila deste aparelho continua subindo (nenhuma venda se perde).
        if (pendentesEnvio > 0) unawaited(enviarFila());
      } else if (fase == Fase.bloqueadoVersao) {
        fase = Fase.iniciando;
        _mudar();
        unawaited(entrar());
      } else {
        notifyListeners();
      }
    } catch (_) {/* sem internet */}
  }

  /// Para testes: aplica uma tabela de versões sem ir ao servidor.
  void aplicarVersoes(List<Linha> linhas) {
    versao = {for (final v in linhas) '${v['plataforma']}': v};
    final v = versao[chaveVersao];
    if (v != null && (v['minima'] as num) > versaoCode) fase = Fase.bloqueadoVersao;
    _mudar();
  }

  Future<List<Linha>> _buscarTudo(String t, [PostgrestFilterBuilder<PostgrestList> Function(PostgrestFilterBuilder<PostgrestList> q)? montar]) async {
    final out = <Linha>[];
    for (var de = 0;; de += 1000) {
      var q = cliente.from(t).select().eq('loja_id', loja);
      if (montar != null) q = montar(q);
      final data = await q.range(de, de + 999);
      out.addAll(data.map((e) => Linha.from(e)));
      if (data.length < 1000) break;
    }
    return out;
  }

  static String _desde(int dias) => DateTime.now().toUtc().subtract(Duration(days: dias)).toIso8601String();

  Future<void> carregar() async {
    _carregando = true;
    _mudouDurante.clear();
    try {
      final r = await Future.wait([
        _buscarTudo('v3_produtos'),
        _buscarTudo('v3_produto_codigos'),
        _buscarTudo('v3_produto_custos'),
        _buscarTudo('v3_fornecedores'),
        _buscarTudo('v3_aparelhos'),
        _buscarTudo('v3_configuracao'),
      ]);
      final vendasSrv = await _buscarTudo('v3_vendas', (q) => q.gte('criado_em', _desde(35)));
      final comItens = vendasSrv.where((v) => v['tem_itens'] == true).map((v) => v['id'] as String).toList();
      final itensSrv = <Linha>[];
      for (var i = 0; i < comItens.length; i += 150) {
        itensSrv.addAll(await _buscarTudo('v3_venda_itens', (q) => q.inFilter('venda_id', comItens.sublist(i, i + 150 > comItens.length ? comItens.length : i + 150))));
      }
      final entradasSrv = await _buscarTudo('v3_entradas', (q) => q.gte('data', _desde(90)));
      final r2_ = await Future.wait([
        _buscarTudo('v3_encomendas', (q) => q.eq('excluido', false).or('status.in.(pendente,separando,pronta),atualizado_em.gte.${_desde(60)}')),
        _buscarTudo('v3_encomenda_itens'),
        _buscarTudo('v3_precos_diarios', (q) => q.gte('dia', _desde(180).substring(0, 10))),
        _buscarTudo('v3_promocoes_sugeridas', (q) => q.gte('dia', _desde(14).substring(0, 10))),
        _buscarTudo('v3_relatorios_diarios', (q) => q.gte('dia', _desde(62).substring(0, 10))),
      ]);
      final entIds = entradasSrv.map((e) => e['id'] as String).toList();
      final entItensSrv = <Linha>[];
      for (var i = 0; i < entIds.length; i += 150) {
        entItensSrv.addAll(await _buscarTudo('v3_entrada_itens', (q) => q.inFilter('entrada_id', entIds.sublist(i, i + 150 > entIds.length ? entIds.length : i + 150))));
      }
      final novo = <String, List<Linha>>{
        'v3_produtos': r[0], 'v3_produto_codigos': r[1], 'v3_produto_custos': r[2], 'v3_fornecedores': r[3], 'v3_aparelhos': r[4], 'v3_configuracao': r[5],
        'v3_vendas': vendasSrv, 'v3_venda_itens': itensSrv, 'v3_entradas': entradasSrv, 'v3_entrada_itens': entItensSrv,
        'v3_encomendas': r2_[0], 'v3_encomenda_itens': r2_[1], 'v3_precos_diarios': r2_[2], 'v3_promocoes_sugeridas': r2_[3], 'v3_relatorios_diarios': r2_[4],
      };
      // o que ainda está pendente (na fila) fica por cima do servidor
      final pendV = vendas.values.where((v) => v['_pendente'] == true).toList();
      final pendE = entradas.values.where((v) => v['_pendente'] == true).toList();
      final pendEnc = encomendas.values.where((v) => v['_pendente'] == true).toList();
      final pendVi = itens.values.where((i) => vendas[i['venda_id']]?['_pendente'] == true).toList();
      final pendEi = entradaItens.values.where((i) => entradas[i['entrada_id']]?['_pendente'] == true).toList();
      final pendEnci = encItens.values.where((i) => encomendas[i['encomenda_id']]?['_pendente'] == true).toList();
      final extras = <String, List<Linha>>{
        'v3_vendas': pendV, 'v3_entradas': pendE, 'v3_encomendas': pendEnc,
        'v3_venda_itens': pendVi, 'v3_entrada_itens': pendEi, 'v3_encomenda_itens': pendEnci,
      };
      for (final t in tabelas.keys) {
        final chave = tabelas[t]!;
        final m = <String, Linha>{for (final x in novo[t]!) chave(x): x};
        for (final x in extras[t] ?? const <Linha>[]) {
          m[chave(x)] = x;
        }
        // mudanças feitas no aparelho (ou recebidas em tempo real) durante o download não são apagadas
        for (final k in col[t]!.keys) {
          if (_mudouDurante.contains('$t|$k')) m[k] = col[t]![k]!;
        }
        for (final k in col[t]!.keys.toList()) {
          if (!m.containsKey(k) && !_mudouDurante.contains('$t|$k')) {
            col[t]!.remove(k);
            (_sujo[t] ??= {})[k] = null;
          }
        }
        for (final e in m.entries) {
          col[t]![e.key] = e.value;
          (_sujo[t] ??= {})[e.key] = e.value;
        }
      }
      final me = aparelhos[uid];
      if (me != null) {
        papel = me['papel'];
        meuNome = me['nome'] ?? meuNome;
      }
      ultimaSync = agoraIso();
      ultimoErro = null;
    } finally {
      _carregando = false;
    }
    for (final op in fila) {
      if (op['erro'] == null && !const ['venda', 'entrada', 'encomenda'].contains(op['tipo'])) _aplicarLocal(op, false);
    }
    _mudar();
  }

  // ---------- tempo real ----------
  RealtimeChannel? _canal;
  Timer? _tReconectar;

  Future<void> assinar() async {
    final s = cliente.auth.currentSession;
    if (s != null) {
      try {
        cliente.realtime.setAuth(s.accessToken);
      } catch (_) {}
    }
    final velho = _canal;
    _canal = null;
    if (velho != null) unawaited(cliente.removeChannel(velho));
    var ch = cliente.channel('banca-$loja-${novoId().substring(0, 8)}');
    for (final t in tabelas.keys) {
      ch = ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: t,
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'loja_id', value: loja),
        callback: (p) => _evento(t, p),
      );
    }
    ch = ch.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'v3_app_versao', callback: (_) => unawaited(checarVersao()));
    final este = ch;
    _canal = ch;
    ch.subscribe((status, [err]) {
      if (!identical(_canal, este) || _fechado) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        final voltou = !tempoReal;
        tempoReal = true;
        online = true;
        _mudar();
        if (voltou) unawaited(carregar().then((_) => enviarFila()).then((_) => vigiar()).catchError((_) => null));
      } else {
        tempoReal = false;
        _mudar();
        _tReconectar?.cancel();
        _tReconectar = Timer(const Duration(seconds: 4), () => unawaited(reconectar()));
      }
    });
  }

  void _evento(String t, PostgresChangePayload p) {
    final chave = tabelas[t]!;
    if (p.eventType == PostgresChangeEvent.delete) {
      try {
        final k = chave(p.oldRecord);
        if (k.isNotEmpty && !k.contains('null')) _del(t, k);
      } catch (_) {}
      _mudar();
      return;
    }
    final row = Linha.from(p.newRecord);
    _put(t, chave(row), row);
    if (t == 'v3_aparelhos' && row['uid'] == uid) {
      papel = row['papel'];
      meuNome = row['nome'] ?? meuNome;
      if (row['bloqueado'] == true) fase = Fase.aparelhoBloqueado;
    }
    _mudar();
  }

  bool _reconectando = false;
  Future<void> reconectar() async {
    if (_reconectando || fase == Fase.precisaCodigo || _fechado) return;
    _reconectando = true;
    try {
      if (fase != Fase.pronto || uid == null) {
        await entrar();
        return;
      }
      await checarVersao();
      if (!tempoReal) await assinar();
      await enviarFila();
    } catch (_) {
    } finally {
      _reconectando = false;
    }
  }

  /// Avisado pela tela quando a internet some/volta.
  void definirOnline(bool v) {
    if (v == online) return;
    online = v;
    if (!v) tempoReal = false;
    _mudar();
    if (v) unawaited(reconectar());
  }

  // ---------- fila de envio ----------
  Linha enfileirar(String tipo, Linha dados) {
    if (tipo == 'venda' && !dados.containsKey('operador')) dados = {...dados, 'operador': operador.isEmpty ? null : operador};
    final op = <String, dynamic>{'id': novoId(), 'tipo': tipo, 'dados': dados, 'criado_em': agoraIso(), 'tentativas': 0};
    // diário local: cópia de tudo que este aparelho vendeu/excluiu (40 dias)
    if (tipo == 'venda') {
      final j = {'venda': dados, 'criado_em': dados['criado_em'] ?? op['criado_em']};
      diario[dados['id']] = j;
      unawaited(db.gravarDiario(dados['id'], j));
    }
    if (tipo == 'excluir_venda') {
      final id = dados['id'] as String;
      final j = {...(diario[id] ?? {'venda': null, 'criado_em': vendas[id]?['criado_em'] ?? op['criado_em']}), 'excluir': true};
      diario[id] = j;
      unawaited(db.gravarDiario(id, j));
    }
    _aplicarLocal(op, true);
    fila = [...fila, op];
    _mudar();
    unawaited(_gravarFila().then((_) => enviarFila()));
    return op;
  }

  Future<void> _executar(Linha op) async {
    if (simularOffline) throw Exception('network: offline (simulado)');
    final d = Linha.from(op['dados'] as Map);
    Future<void> rpc(String nome, Linha args) async {
      await cliente.rpc(nome, params: args);
    }

    switch (op['tipo']) {
      case 'venda':
        return rpc('v3_registrar_venda', {'p_loja': loja, 'p': d, 'p_plataforma': plataforma, 'p_versao': versaoCode});
      case 'excluir_venda':
        return rpc('v3_excluir_venda', {'p_loja': loja, 'p_id': d['id']});
      case 'entrada':
        return rpc('v3_registrar_entrada', {'p_loja': loja, 'p': d, 'p_plataforma': plataforma, 'p_versao': versaoCode});
      case 'produto':
        return rpc('v3_salvar_produto', {'p_loja': loja, 'p': d});
      case 'codigo':
        return rpc('v3_vincular_codigo', {'p_loja': loja, 'p_codigo': d['codigo'], 'p_produto': d['produto_id']});
      case 'fornecedor':
        return rpc('v3_salvar_fornecedor', {'p_loja': loja, 'p': d});
      case 'preco':
        return rpc('v3_definir_preco', {'p_loja': loja, 'p_produto': d['produto_id'], 'p_preco': d['preco'], 'p_margem': d['margem']});
      case 'contagem':
        return rpc('v3_contagem', {'p_loja': loja, 'p': d});
      case 'perda':
        return rpc('v3_registrar_perda', {'p_loja': loja, 'p_produto': d['produto_id'], 'p_quantidade': d['quantidade'], 'p_ref': d['id']});
      case 'config':
        return rpc('v3_salvar_configuracao', {'p_loja': loja, 'p': d});
      case 'encomenda':
        return rpc('v3_salvar_encomenda', {'p_loja': loja, 'p': d});
      case 'promocao':
        return rpc('v3_definir_promocao',
            {'p_loja': loja, 'p_produto': d['produto_id'], 'p_preco': d['preco'], 'p_dias': d['dias'] ?? 3, 'p_dia_sugestao': d['dia_sugestao']});
      case 'responder_promocao':
        return rpc('v3_responder_promocao', {'p_loja': loja, 'p_dia': d['dia'], 'p_produto': d['produto_id'], 'p_status': d['status']});
    }
  }

  bool _enviandoAgora = false;
  Future<void> enviarFila() async {
    if (_enviandoAgora || !podeEnviar) return;
    _enviandoAgora = true;
    enviando = fila.any((o) => o['erro'] == null);
    _mudar();
    try {
      for (;;) {
        final i = fila.indexWhere((o) => o['erro'] == null);
        if (i < 0) break;
        final op = fila[i];
        try {
          await _executar(op);
          final d = op['dados'] as Map;
          if (op['tipo'] == 'venda') _marcarEnviada('v3_vendas', d['id']);
          if (op['tipo'] == 'entrada') _marcarEnviada('v3_entradas', d['id']);
          if (op['tipo'] == 'encomenda') _marcarEnviada('v3_encomendas', d['id']);
          fila = fila.where((o) => o['id'] != op['id']).toList();
          online = true;
          ultimoErro = null;
          _mudar();
          await _gravarFila();
        } catch (e) {
          final m = msgErro(e);
          if (m.contains('versao_antiga')) {
            await checarVersao();
            break;
          }
          if (ehErroDeRede(e)) {
            if (RegExp('JWT|sem_login').hasMatch(m)) {
              try {
                await cliente.auth.refreshSession();
              } catch (_) {}
            }
            if (RegExp('fetch|network|Socket|host lookup|offline', caseSensitive: false).hasMatch(m)) online = false;
            ultimoErro = null;
            _mudar();
            break;
          }
          // erro de regra: guarda com o erro e segue com as outras
          fila = [
            for (final o in fila) o['id'] == op['id'] ? {...o, 'tentativas': (o['tentativas'] as int) + 1, 'erro': traduzirErro(m)} : o
          ];
          ultimoErro = traduzirErro(m);
          _mudar();
          await _gravarFila();
        }
      }
    } finally {
      _enviandoAgora = false;
      enviando = false;
      _mudar();
    }
  }

  void descartarOp(String id) {
    fila = fila.where((o) => o['id'] != id).toList();
    _mudar();
    unawaited(_gravarFila());
  }

  void tentarDeNovo(String id) {
    fila = [for (final o in fila) o['id'] == id ? ({...o}..remove('erro')) : o];
    _mudar();
    unawaited(_gravarFila().then((_) => enviarFila()));
  }

  static String traduzirErro(String m) {
    if (m.contains('so_admin')) return 'Só o Admin pode fazer isso.';
    if (m.contains('produto_inexistente')) return 'Produto não existe mais.';
    if (m.contains('codigo_ja_usado')) return 'Esse código já é de outro produto.';
    if (m.contains('quantidade_invalida')) return 'Quantidade inválida.';
    if (m.contains('sem_acesso')) return 'Este aparelho não tem acesso à loja.';
    if (m.contains('bloqueado')) return 'Aparelho bloqueado pelo Admin.';
    return m.length > 140 ? m.substring(0, 140) : m;
  }

  void _marcarEnviada(String t, String id) {
    final a = col[t]![id];
    if (a != null && a['_pendente'] == true) _put(t, id, {...a}..remove('_pendente'));
  }

  // ---------- aplicação otimista ----------
  Linha _custoVazio(String pid) =>
      {'loja_id': loja, 'produto_id': pid, 'estoque': 0, 'custo_medio': null, 'custo_ultimo': null, 'ultima_entrada_em': null, 'atualizado_em': agoraIso()};

  void _aplicarLocal(Linha op, bool novo) {
    final d = Linha.from(op['dados'] as Map);
    final agora = agoraIso();
    switch (op['tipo']) {
      case 'venda':
        final its = List<Map>.from(d['itens'] ?? const []);
        final v = <String, dynamic>{
          'loja_id': loja, 'id': d['id'], 'total': d['total'], 'forma': d['forma'], 'recebido': d['recebido'], 'troco': d['troco'], 'desconto': 0,
          'origem': 'v3', 'tem_itens': its.isNotEmpty, 'custo_total': null, 'aparelho': uid, 'excluido': false, 'criado_em': d['criado_em'],
          'atualizado_em': agora, 'operador': d['operador'], '_pendente': true,
        };
        var custoTot = 0.0;
        var semCusto = false;
        for (var i = 0; i < its.length; i++) {
          final it = its[i];
          final pid = it['produto_id'] as String?;
          final c = pid == null ? null : custos[pid];
          final p = pid == null ? null : produtos[pid];
          double? cu;
          if (c != null) cu = p?['base_custo'] == 'ultimo' ? (n(c['custo_ultimo']) ?? n(c['custo_medio'])) : (n(c['custo_medio']) ?? n(c['custo_ultimo']));
          if (cu == null) {
            semCusto = true;
          } else {
            custoTot += cu * n0(it['quantidade']);
          }
          final iid = (it['id'] as String?) ?? '${d['id']}-${i + 1}';
          _put('v3_venda_itens', iid, {
            'loja_id': loja, 'id': iid, 'venda_id': d['id'], 'produto_id': pid, 'nome': it['nome'], 'unidade': it['unidade'],
            'quantidade': it['quantidade'], 'preco_unit': it['preco_unit'], 'custo_unit': cu, 'total': it['total'],
          });
          if (c != null && novo) _put('v3_produto_custos', pid!, {...c, 'estoque': n0(c['estoque']) - n0(it['quantidade'])});
        }
        if (its.isNotEmpty) v['custo_total'] = semCusto ? null : r2(custoTot);
        _put('v3_vendas', d['id'], v);
      case 'excluir_venda':
        final v = vendas[d['id']];
        if (v != null) _put('v3_vendas', d['id'], {...v, 'excluido': true});
      case 'entrada':
        final its = List<Map>.from(d['itens'] ?? const []);
        final totalValor = its.fold<double>(0, (s, i) => s + n0(i['valor_pago']));
        final frete = n0(d['frete']);
        _put('v3_entradas', d['id'], {
          'loja_id': loja, 'id': d['id'], 'fornecedor_id': (d['fornecedor_id'] as String?)?.isEmpty == true ? null : d['fornecedor_id'],
          'data': d['data'] ?? agora, 'frete': frete, 'total': totalValor + frete, 'observacao': d['observacao'], 'excluido': false, 'criado_em': agora, '_pendente': true,
        });
        for (final it in its) {
          final valor = n0(it['valor_pago']), qtd = n0(it['quantidade']), perda = n0(it['perda_pct']);
          final freteParte = totalValor > 0 ? frete * valor / totalValor : 0.0;
          final cef = custoEfetivo(valor, qtd, perda, freteParte);
          _put('v3_entrada_itens', it['id'], {
            'loja_id': loja, 'id': it['id'], 'entrada_id': d['id'], 'produto_id': it['produto_id'], 'quantidade': qtd, 'valor_pago': valor,
            'perda_pct': perda, 'custo_unitario': valor > 0 ? valor / qtd : null, 'custo_efetivo': cef, 'validade_em': it['validade_em'],
          });
          final pid = it['produto_id'] as String;
          final c = custos[pid] ?? _custoVazio(pid);
          final util = qtd * (1 - perda / 100);
          final est = n0(c['estoque']);
          _put('v3_produto_custos', pid, {
            ...c,
            'estoque': (est < 0 ? 0 : est) + util,
            'custo_medio': custoMedioNovo(est, n(c['custo_medio']), util, cef),
            'custo_ultimo': cef ?? n(c['custo_ultimo']),
            'ultima_entrada_em': agora,
          });
        }
      case 'produto':
        final atual = produtos[d['id']];
        final p = <String, dynamic>{
          ...(atual ??
              {
                'loja_id': loja, 'categoria': null, 'preco_promocional': null, 'promo_inicia_em': null, 'promo_expira_em': null, 'margem_desejada': null,
                'base_custo': 'medio', 'perda_padrao': 0, 'estoque_minimo': null, 'validade_dias': null, 'fornecedor_id': null, 'ativo': true, 'ordem': 0,
                'excluido': false, 'criado_em': agora, 'unidade': 'un', 'preco': 0, 'nome': '',
              }),
          ...d,
          'atualizado_em': agora,
        }..remove('codigos');
        // Caixa não define preço: produto novo dele fica sem preço até o Admin definir (igual ao servidor)
        if (atual == null && !admin) p['preco'] = 0;
        if (d['codigos'] is List) {
          final cods = List<String>.from(d['codigos']);
          if (admin) {
            for (final k in codigos.keys.toList()) {
              if (codigos[k]!['produto_id'] == d['id'] && !cods.contains(k)) _del('v3_produto_codigos', k);
            }
          }
          for (final c in cods) {
            _put('v3_produto_codigos', c, {'loja_id': loja, 'codigo': c, 'produto_id': d['id']});
          }
        }
        if (custos[d['id']] == null) _put('v3_produto_custos', d['id'], _custoVazio(d['id']));
        _put('v3_produtos', d['id'], p);
      case 'codigo':
        _put('v3_produto_codigos', d['codigo'], {'loja_id': loja, 'codigo': d['codigo'], 'produto_id': d['produto_id']});
      case 'fornecedor':
        _put('v3_fornecedores', d['id'], {...(fornecedores[d['id']] ?? {}), 'loja_id': loja, 'ativo': true, 'excluido': false, ...d, 'atualizado_em': agora});
      case 'preco':
        final p = produtos[d['produto_id']];
        if (p != null) _put('v3_produtos', p['id'], {...p, 'preco': d['preco'], 'margem_desejada': d['margem'] ?? p['margem_desejada']});
      case 'contagem':
        for (final it in List<Map>.from(d['itens'] ?? const [])) {
          final pid = it['produto_id'] as String;
          final c = custos[pid] ?? _custoVazio(pid);
          _put('v3_produto_custos', pid, {...c, 'estoque': it['quantidade'], 'custo_medio': it['custo'] ?? c['custo_medio'], 'custo_ultimo': c['custo_ultimo'] ?? it['custo']});
        }
      case 'perda':
        final c = custos[d['produto_id']];
        if (c != null && novo) _put('v3_produto_custos', d['produto_id'], {...c, 'estoque': n0(c['estoque']) - n0(d['quantidade'])});
      case 'config':
        _put('v3_configuracao', loja, {...(config ?? {'loja_id': loja, 'margem_padrao': margemPadrao, 'arredondamento': '49_99', 'modo_margem': 'venda'}), ...d});
      case 'encomenda':
        final atual = encomendas[d['id']];
        final its = d.remove('itens');
        _put('v3_encomendas', d['id'], {
          ...(atual ??
              {
                'loja_id': loja, 'cliente': null, 'telefone': null, 'tipo': 'retirada', 'endereco': null, 'data_entrega': null, 'descricao': null,
                'status': 'pendente', 'valor': 0, 'sinal': 0, 'pago': false, 'forma_pagamento': null, 'pago_em': null, 'concluido_em': null,
                'excluido': false, 'criado_em': d['criado_em'] ?? agora,
              }),
          ...d,
          'atualizado_em': agora,
          '_pendente': true,
        });
        if (its is List) {
          for (final k in encItens.keys.toList()) {
            if (encItens[k]!['encomenda_id'] == d['id']) _del('v3_encomenda_itens', k);
          }
          for (var i = 0; i < its.length; i++) {
            final it = its[i] as Map;
            final iid = (it['id'] as String?) ?? '${d['id']}-${i + 1}';
            _put('v3_encomenda_itens', iid, {
              'loja_id': loja, 'id': iid, 'encomenda_id': d['id'], 'produto_id': it['produto_id'], 'nome': it['nome'],
              'quantidade': it['quantidade'], 'preco_unit': it['preco_unit'] ?? 0,
            });
          }
        }
      case 'promocao':
        final p = produtos[d['produto_id']];
        if (p != null) {
          final fim = d['preco'] == null ? null : DateTime.now().toUtc().add(Duration(days: (d['dias'] ?? 3) as int)).toIso8601String();
          _put('v3_produtos', p['id'], {
            ...p, 'preco_promocional': d['preco'], 'promo_inicia_em': d['preco'] == null ? null : agora, 'promo_expira_em': fim,
          });
        }
        if (d['dia_sugestao'] != null) {
          final k = '${d['dia_sugestao']}|${d['produto_id']}';
          final pr = promocoes[k];
          if (pr != null) _put('v3_promocoes_sugeridas', k, {...pr, 'status': 'aceita'});
        }
      case 'responder_promocao':
        final k = '${d['dia']}|${d['produto_id']}';
        final pr = promocoes[k];
        if (pr != null) _put('v3_promocoes_sugeridas', k, {...pr, 'status': d['status']});
    }
  }

  // ---------- ações diretas (precisam de internet) ----------
  Future<Linha> criarConvite(String papelConvite) async {
    try {
      final r = await cliente.rpc('v3_criar_convite', params: {'p_loja': loja, 'p_papel': papelConvite});
      return Linha.from(r as Map);
    } catch (e) {
      throw Exception(traduzirErro(msgErro(e)));
    }
  }

  Future<void> renomearAparelho(String nome, [String? outroUid]) async {
    try {
      await cliente.rpc('v3_renomear_aparelho', params: {'p_loja': loja, 'p_nome': nome, 'p_uid': outroUid});
    } catch (e) {
      throw Exception(traduzirErro(msgErro(e)));
    }
    if (outroUid == null || outroUid == uid) {
      await db.definirPref('nome', nome);
      meuNome = nome;
      _mudar();
    }
  }

  Future<void> definirAparelho(String alvo, String? novoPapel, bool? bloqueado) async {
    try {
      await cliente.rpc('v3_definir_aparelho', params: {'p_loja': loja, 'p_uid': alvo, 'p_papel': novoPapel, 'p_bloqueado': bloqueado});
    } catch (e) {
      throw Exception(traduzirErro(msgErro(e)));
    }
  }

  /// Pede ao servidor o relatório do dia (Admin) — também atualiza as sugestões de promoção.
  Future<Linha?> relatorioAgora([String? dia]) async {
    try {
      final r = await cliente.rpc('v3_relatorio_agora', params: {'p_loja': loja, 'p_dia': dia});
      unawaited(carregar().catchError((_) {}));
      return r == null ? null : Linha.from(r as Map);
    } catch (e) {
      throw Exception(traduzirErro(msgErro(e)));
    }
  }

  // ---------- calendário de vendas ----------
  /// Totais por dia (São Paulo, só ativas) do servidor + vendas deste aparelho que ainda estão na fila.
  /// Sem internet: usa só a cópia local (últimos ~35 dias).
  Future<({List<Linha> dias, bool doServidor})> vendasPorDia() async {
    final porDia = <String, Linha>{};
    var doServidor = false;
    try {
      if (simularOffline) throw Exception('offline');
      final r = await cliente.rpc('v3_vendas_por_dia', params: {'p_loja': loja});
      for (final x in (r as List)) {
        final m = Linha.from(x as Map);
        porDia['${m['dia']}'.substring(0, 10)] = {'dia': '${m['dia']}'.substring(0, 10), 'vendas': (m['vendas'] as num).toInt(), 'total': n0(m['total'])};
      }
      doServidor = true;
    } catch (_) {}
    for (final v in vendas.values) {
      if (v['excluido'] == true) continue;
      if (doServidor && v['_pendente'] != true) continue;
      final d = diaSP(v['criado_em']);
      final a = porDia[d] ?? {'dia': d, 'vendas': 0, 'total': 0.0};
      porDia[d] = {'dia': d, 'vendas': (a['vendas'] as int) + 1, 'total': r2(n0(a['total']) + n0(v['total']))};
    }
    return (dias: porDia.values.toList(), doServidor: doServidor);
  }

  /// Vendas ativas de um dia (São Paulo), mais antigas primeiro.
  Future<List<Linha>> vendasDoDia(String dia) async {
    final ini = DateTime.parse('${dia}T03:00:00Z');
    final fim = ini.add(const Duration(days: 1));
    final out = <String, Linha>{};
    try {
      if (simularOffline) throw Exception('offline');
      final r = await cliente
          .from('v3_vendas')
          .select('id,total,forma,operador,criado_em,origem,tem_itens,excluido')
          .eq('loja_id', loja)
          .eq('excluido', false)
          .gte('criado_em', ini.toIso8601String())
          .lt('criado_em', fim.toIso8601String())
          .order('criado_em')
          .limit(2000);
      for (final x in r) {
        out[x['id'] as String] = Linha.from(x);
      }
    } catch (_) {}
    for (final v in vendas.values) {
      if (v['excluido'] != true && diaSP(v['criado_em']) == dia) out.putIfAbsent(v['id'], () => v);
    }
    return out.values.toList()..sort((a, b) => DateTime.parse(a['criado_em']).compareTo(DateTime.parse(b['criado_em'])));
  }

  // ---------- operador (quem está no caixa) ----------
  void definirOperador(String nome) {
    final nn = nome.trim().length > 40 ? nome.trim().substring(0, 40) : nome.trim();
    operador = nn;
    unawaited(db.definirPref('operador', nn));
    if (nn.isNotEmpty) {
      operadoresRecentes = [nn, ...operadoresRecentes.where((x) => x != nn)].take(6).toList();
      unawaited(db.definirPref('operadores', jsonEncode(operadoresRecentes)));
    }
    _mudar();
    unawaited(vigiar()); // avisa o servidor, sem travar nada
  }

  // ---------- vigia da sincronização ----------
  /// Mesmo cálculo do servidor (v3_manifesto): por dia (horário de Brasília) n, soma e sha256 dos ids.
  static Map<String, Linha> manifestoLocal(Iterable<Linha> vs) {
    final dias = <String, ({List<int> nc, List<String> ids})>{};
    for (final v in vs) {
      final d = dias.putIfAbsent(diaSP(v['criado_em'] as String), () => (nc: [0, 0], ids: <String>[]));
      if (v['excluido'] != true) {
        d.nc[0]++;
        d.nc[1] += (n0(v['total']) * 100).round();
      }
      d.ids.add('${v['id']}${v['excluido'] == true ? ':x' : ''}');
    }
    final out = <String, Linha>{};
    for (final e in dias.entries) {
      e.value.ids.sort((a, b) => a.compareTo(b));
      out[e.key] = {'n': e.value.nc[0], 'soma': e.value.nc[1] / 100, 'hash': sha256.convert(utf8.encode(e.value.ids.join(','))).toString()};
    }
    return out;
  }

  static bool manifestosIguais(Linha? a, Linha? b) =>
      a != null && b != null && a['n'] == b['n'] && (n0(a['soma']) * 100).round() == (n0(b['soma']) * 100).round() && a['hash'] == b['hash'];

  /// Atraso: há quanto tempo a operação mais antiga está esperando para subir (segundos).
  int atrasoSeg() {
    final pend = fila.where((o) => o['erro'] == null);
    if (pend.isEmpty) return 0;
    final mais = pend.map((o) => DateTime.parse(o['criado_em']).millisecondsSinceEpoch).reduce((a, b) => a < b ? a : b);
    final s = ((DateTime.now().millisecondsSinceEpoch - mais) / 1000).round();
    return s < 0 ? 0 : s;
  }

  Linha _montarPayload(Linha v) {
    final its = itens.values.where((i) => i['venda_id'] == v['id']).map((i) => {
          'id': i['id'], 'produto_id': i['produto_id'], 'nome': i['nome'], 'unidade': i['unidade'], 'quantidade': i['quantidade'],
          'preco_unit': i['preco_unit'], 'total': i['total'],
        });
    return {
      'id': v['id'], 'total': v['total'], 'forma': v['forma'], 'recebido': v['recebido'], 'troco': v['troco'], 'criado_em': v['criado_em'],
      'operador': v['operador'], 'itens': its.toList(),
    };
  }

  /// Põe de novo na fila (sem mexer no estoque local, que já foi descontado).
  void _reenfileirar(String tipo, Linha dados) {
    if (fila.any((o) => o['tipo'] == tipo && (o['dados'] as Map)['id'] == dados['id'])) return;
    final criado = dados['criado_em'] is String ? dados['criado_em'] : (diario[dados['id']]?['criado_em'] ?? agoraIso());
    fila = [...fila, {'id': novoId(), 'tipo': tipo, 'dados': dados, 'criado_em': criado, 'tentativas': 0}];
    final v = vendas[dados['id']];
    if (v != null && tipo == 'venda') _put('v3_vendas', v['id'], {...v, '_pendente': true});
  }

  Future<Linha> sinal(Linha extra) async {
    final r = await cliente.rpc('v3_sync_sinal', params: {
      'p_loja': loja,
      'p_versao': versaoCode,
      'p': {
        'operador': operador.isEmpty ? null : operador,
        'pendentes': fila.where((o) => o['erro'] == null).length,
        'atraso_seg': atrasoSeg(),
        'faltando_servidor': vigia.faltandoServidor,
        'faltando_aparelho': vigia.faltandoAparelho,
        ...extra,
      },
    });
    return Linha.from(r as Map);
  }

  bool _vigiando = false;
  bool get vigiando => _vigiando;

  /// Compara o aparelho com o servidor, dia a dia (7 dias; "tudo" = 34 dias).
  /// Falta no servidor → reenvia a cópia guardada no aparelho. Falta no aparelho → baixa do servidor.
  Future<({int reenviadas, int baixadas})?> vigiar([bool tudo = false]) async {
    if (_vigiando || fase != Fase.pronto || uid == null || !online) return null;
    _vigiando = true;
    vigia.rodando = true;
    _mudar();
    try {
      final de = diaSP(DateTime.now().subtract(Duration(days: tudo ? 34 : 7)));
      final r = await sinal({'de': de, 'em_dia': false});
      final dias = Map<String, dynamic>.from(r['dias'] as Map);
      final naFila = fila.where((o) => o['tipo'] == 'venda' || o['tipo'] == 'excluir_venda').map((o) => (o['dados'] as Map)['id'] as String).toSet();
      final locais = vendas.values.where((v) => diaSP(v['criado_em']).compareTo(de) >= 0 && !naFila.contains(v['id'])).toList();
      final local = manifestoLocal(locais);
      final suspeitos = <String>{};
      for (final dia in {...local.keys, ...dias.keys}) {
        if (dia.compareTo(de) >= 0 && !manifestosIguais(local[dia], dias[dia] == null ? null : Linha.from(dias[dia]))) suspeitos.add(dia);
      }
      for (final e in diario.entries) {
        if (e.value['venda'] != null && diaSP(e.value['criado_em']).compareTo(de) >= 0 && !vendas.containsKey(e.key) && !naFila.contains(e.key)) {
          suspeitos.add(diaSP(e.value['criado_em']));
        }
      }
      var reenviadas = 0;
      final baixar = <String>[];
      for (final dia in (suspeitos.toList()..sort())) {
        final data = await cliente.rpc('v3_sync_ids', params: {'p_loja': loja, 'p_dia': dia});
        final srv = <String, bool>{for (final x in (data as List)) x[0] as String: x[1] as bool};
        for (final e in srv.entries) {
          if (naFila.contains(e.key)) continue;
          final l = vendas[e.key];
          if (l == null || ((l['excluido'] == true) != e.value && (e.value || diario[e.key]?['excluir'] != true))) baixar.add(e.key);
        }
        final doDia = <String, Linha?>{};
        for (final v in locais) {
          if (diaSP(v['criado_em']) == dia) doDia[v['id']] = v;
        }
        for (final e in diario.entries) {
          if (diaSP(e.value['criado_em']) == dia && !doDia.containsKey(e.key) && !naFila.contains(e.key)) doDia[e.key] = vendas[e.key];
        }
        for (final e in doDia.entries) {
          final id = e.key, v = e.value;
          final s = srv[id];
          final j = diario[id];
          if (s == null) {
            final payload = j?['venda'] != null ? Linha.from(j!['venda']) : (v != null && v['aparelho'] == uid ? _montarPayload(v) : null);
            if (payload != null) {
              _reenfileirar('venda', payload);
              reenviadas++;
              if (v?['excluido'] == true || j?['excluir'] == true) _reenfileirar('excluir_venda', {'id': id});
            } else if (v != null) {
              _del('v3_vendas', id); // venda de outro aparelho que o servidor não tem: some até chegar do servidor
            }
          } else if (j?['excluir'] == true && !s) {
            _reenfileirar('excluir_venda', {'id': id});
            reenviadas++;
          }
        }
      }
      if (baixar.isNotEmpty) await _baixarVendas(baixar);
      if (reenviadas > 0) await _gravarFila();
      final emDia = reenviadas == 0 && baixar.isEmpty && !fila.any((o) => o['erro'] == null);
      final agora = agoraIso();
      vigia
        ..em = agora
        ..okEm = emDia ? agora : vigia.okEm
        ..faltandoServidor = reenviadas
        ..faltandoAparelho = baixar.length
        ..rodando = false
        ..erro = null;
      _mudar();
      if (reenviadas > 0 || baixar.isNotEmpty || emDia) await sinal({'de': diaSP(), 'em_dia': emDia});
      if (reenviadas > 0) unawaited(enviarFila());
      return (reenviadas: reenviadas, baixadas: baixar.length);
    } catch (e) {
      vigia
        ..rodando = false
        ..erro = ehErroDeRede(e) ? null : traduzirErro(msgErro(e));
      _mudar();
      return null;
    } finally {
      _vigiando = false;
      if (vigia.rodando) {
        vigia.rodando = false;
        _mudar();
      }
    }
  }

  Future<void> _baixarVendas(List<String> ids) async {
    for (var i = 0; i < ids.length; i += 150) {
      final parte = ids.sublist(i, i + 150 > ids.length ? ids.length : i + 150);
      for (final v in await _buscarTudo('v3_vendas', (q) => q.inFilter('id', parte))) {
        _put('v3_vendas', v['id'], v);
      }
      for (final it in await _buscarTudo('v3_venda_itens', (q) => q.inFilter('venda_id', parte))) {
        _put('v3_venda_itens', it['id'], it);
      }
    }
  }

  /// Botão "Reenviar tudo": tenta de novo o que deu erro de rede, recarrega e confere 34 dias.
  Future<({int reenviadas, int baixadas})?> reenviarTudo() async {
    fila = [
      for (final o in fila)
        (o['erro'] != null && RegExp('internet|rede|fetch|network|timeout', caseSensitive: false).hasMatch(o['erro'])) ? ({...o}..remove('erro')) : o
    ];
    await _gravarFila();
    try {
      await reconectar();
    } catch (_) {}
    if (fase == Fase.pronto && online) {
      try {
        await carregar();
      } catch (_) {}
    }
    try {
      await enviarFila();
    } catch (_) {}
    for (var i = 0; i < 60 && _vigiando; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return vigiar(true);
  }

  // ---------- usado pelos testes ----------
  @visibleForTesting
  void esquecerVenda(String id) {
    _del('v3_vendas', id);
    _mudar();
  }

  @visibleForTesting
  Future<void> perderFila() async {
    fila = [];
    _mudar();
    await _gravarFila();
  }

  // ---------- resumos ----------
  /// Resumo do dia (vendas, total, lucro). Venda só com valor usa a margem padrão como estimativa.
  ({int n, double total, double lucro, bool estimado}) resumoDia([String? dia]) {
    final d = dia ?? diaSP();
    var nn = 0;
    var total = 0.0, lucro = 0.0;
    var estimado = false;
    for (final v in vendas.values) {
      if (v['excluido'] == true || diaSP(v['criado_em']) != d) continue;
      nn++;
      final t = n0(v['total']);
      total += t;
      if (v['tem_itens'] == true && v['custo_total'] != null) {
        lucro += t - n0(v['custo_total']);
      } else {
        lucro += t * margemPadraoLoja / 100;
        estimado = true;
      }
    }
    return (n: nn, total: r2(total), lucro: r2(lucro), estimado: estimado);
  }
}
