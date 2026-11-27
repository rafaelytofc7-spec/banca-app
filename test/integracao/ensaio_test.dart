// Testes de ponta a ponta do motor do Banca na loja de TESTE "ensaio" (mesma base v3).
// Usa sessões anônimas guardadas fora do repositório (o Supabase limita logins anônimos por hora).
// Uso: flutter test test/integracao  (precisa de /home/box/.secrets/controle-vendas/*)
@Tags(['integracao'])
library;

import 'dart:convert';
import 'dart:io';
import 'package:banca/nucleo/banco.dart';
import 'package:banca/nucleo/calc.dart';
import 'package:banca/nucleo/calendario.dart';
import 'package:banca/nucleo/loja.dart';
import 'package:banca/nucleo/produtos.dart';
import 'package:banca/nucleo/util.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';

const url = 'https://zmsertdphnhaontkojqa.supabase.co';
const lojaTeste = 'ensaio';
final segredos = '/home/box/.secrets';
final pastaSess = Directory('$segredos/banca/sessoes-teste');

Future<SupabaseClient> sessao(String nome, String chave) async {
  final c = SupabaseClient(url, chave, authOptions: const AuthClientOptions(autoRefreshToken: false));
  final f = File('${pastaSess.path}/$nome.json');
  if (f.existsSync()) {
    try {
      await c.auth.recoverSession(f.readAsStringSync());
    } catch (_) {}
  }
  if (c.auth.currentSession == null) await c.auth.signInAnonymously();
  pastaSess.createSync(recursive: true);
  f.writeAsStringSync(jsonEncode(c.auth.currentSession!.toJson()));
  return c;
}

Future<void> esperar(bool Function() ok, {int seg = 20, String? oque}) async {
  for (var i = 0; i < seg * 10; i++) {
    if (ok()) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  fail('tempo esgotado esperando: ${oque ?? 'condição'}');
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SupabaseClient cCaixa, cAdmin;
  late Loja caixa, admin;
  final tag = novoId().substring(0, 6);
  final codigoBarras = '789${DateTime.now().millisecondsSinceEpoch.toString().substring(3)}';
  final pid = 'banca-teste-$tag';
  final vendasDoTeste = <String>[];

  setUpAll(() async {
    final chave = File('$segredos/controle-vendas/supabase-publishable.key').readAsStringSync().trim();
    final cods = jsonDecode(File('$segredos/controle-vendas/v3-codigos.json').readAsStringSync()) as Map;
    cCaixa = await sessao('caixa-ensaio', chave);
    cAdmin = await sessao('admin-ensaio', chave);
    caixa = Loja(db: Banco(NativeDatabase.memory()), cliente: cCaixa, loja: lojaTeste, plataforma: 'android', chaveVersao: 'banca-android');
    admin = Loja(db: Banco(NativeDatabase.memory()), cliente: cAdmin, loja: lojaTeste, plataforma: 'windows', chaveVersao: 'banca-windows');
    await caixa.iniciar(timers: false);
    await admin.iniciar(timers: false);
    if (admin.papel != 'admin') {
      final erro = await admin.usarCodigo(cods[lojaTeste]['codigo_recuperacao'] as String);
      expect(erro, isNull, reason: 'Admin pelo código de recuperação');
    }
    caixa.definirOperador('Teste automático');
  });

  tearDownAll(() async {
    // limpa o que o teste criou na loja de ensaio (vendas excluídas, produto apagado)
    for (final id in vendasDoTeste) {
      if (caixa.vendas[id]?['excluido'] != true) caixa.enfileirar('excluir_venda', {'id': id});
    }
    await caixa.enviarFila();
    if (admin.produtos[pid] != null) {
      admin.enfileirar('produto', {'id': pid, 'excluido': true, 'ativo': false});
      await admin.enviarFila();
    }
    await caixa.gravarAgora();
    caixa.dispose();
    admin.dispose();
  });

  test('APK entra sozinho como Caixa; computador entra como Admin pelo código de recuperação', () {
    expect(caixa.fase, Fase.pronto);
    expect(caixa.papel, 'caixa');
    expect(admin.fase, Fase.pronto);
    expect(admin.papel, 'admin');
  });

  test('Admin cadastra produto com preço (35%, ,49/,99) e o Caixa recebe em tempo real', () async {
    final preco = precoSugerido(3.70, admin.margemPadraoLoja, admin.arredondamento, admin.modoMargem)!;
    expect(preco.toStringAsFixed(2), anyOf('5.99', '5.49', '6.49')); // 3,70 / 0,65 = 5,69 → 5,99 com 35%
    admin.enfileirar('produto', {'id': pid, 'nome': 'Teste Banca $tag', 'unidade': 'kg', 'preco': preco, 'codigos': [codigoBarras]});
    await admin.enviarFila();
    expect(admin.fila, isEmpty);
    await esperar(() => caixa.produtos[pid] != null && caixa.codigos[codigoBarras] != null, oque: 'produto chegar no Caixa');
    expect(n(caixa.produtos[pid]!['preco']), preco);
  });

  test('Caixa registra entrada de mercadoria (custo efetivo) mas não define preço', () async {
    caixa.enfileirar('entrada', {
      'id': 'ent-$tag', 'data': agoraIso(),
      'itens': [{'id': 'ent-$tag-1', 'produto_id': pid, 'quantidade': 10, 'valor_pago': 37.0, 'perda_pct': 0}],
    });
    await caixa.enviarFila();
    expect(caixa.fila, isEmpty);
    final c = await cCaixa.from('v3_produto_custos').select().eq('loja_id', lojaTeste).eq('produto_id', pid).single();
    expect(n(c['custo_ultimo']), closeTo(3.70, 0.001));
    final antes = n(caixa.produtos[pid]!['preco']);
    caixa.enfileirar('preco', {'produto_id': pid, 'preco': 1.0});
    await caixa.enviarFila();
    final op = caixa.fila.single;
    expect(op['erro'], 'Só o Admin pode fazer isso.');
    caixa.descartarOp(op['id']);
    final p = await cCaixa.from('v3_produtos').select('preco').eq('loja_id', lojaTeste).eq('id', pid).single();
    expect(n(p['preco']), antes);
    // histórico de custo por fornecedor: só Admin lê
    final pdCaixa = await cCaixa.from('v3_precos_diarios').select().eq('loja_id', lojaTeste).eq('produto_id', pid);
    expect(pdCaixa, isEmpty);
    final pdAdmin = await cAdmin.from('v3_precos_diarios').select().eq('loja_id', lojaTeste).eq('produto_id', pid);
    expect(pdAdmin, isNotEmpty);
  });

  test('Caixa vende por código de barras (com itens) e venda rápida só com valor', () async {
    final achado = acharPorCodigo(codigoBarras, caixa.produtos, caixa.codigos)!;
    final pv = precoVenda(achado.produto);
    final v1 = novoId();
    caixa.enfileirar('venda', {
      'id': v1, 'total': r2(pv * 1.5), 'forma': 'pix', 'criado_em': agoraIso(),
      'itens': [{'id': '$v1-1', 'produto_id': pid, 'nome': achado.produto['nome'], 'unidade': 'kg', 'quantidade': 1.5, 'preco_unit': pv, 'total': r2(pv * 1.5)}],
    });
    final v2 = novoId();
    caixa.enfileirar('venda', {'id': v2, 'total': 4.75, 'forma': 'dinheiro', 'recebido': 5, 'troco': 0.25, 'criado_em': agoraIso()});
    vendasDoTeste.addAll([v1, v2]);
    await caixa.enviarFila();
    expect(caixa.fila, isEmpty);
    final srv = await cCaixa.from('v3_vendas').select().eq('loja_id', lojaTeste).inFilter('id', [v1, v2]);
    expect(srv.length, 2);
    final s1 = srv.firstWhere((x) => x['id'] == v1);
    expect(s1['tem_itens'], true);
    expect(n(s1['custo_total']), closeTo(3.70 * 1.5, 0.01));
    expect(s1['operador'], 'Teste automático');
    // lucro do dia aparece para o Caixa
    expect(caixa.resumoDia().lucro, greaterThan(0));
    // o Admin vê a venda chegar em tempo real
    await esperar(() => admin.vendas[v1] != null, oque: 'venda chegar no Admin');
  });

  test('Sem internet: vendas ficam na fila e sobem quando a conexão volta', () async {
    caixa.simularOffline = true;
    final v = novoId();
    caixa.enfileirar('venda', {'id': v, 'total': 2.49, 'forma': 'pix', 'criado_em': agoraIso()});
    vendasDoTeste.add(v);
    await caixa.enviarFila();
    expect(caixa.fila.length, 1);
    expect(caixa.vendas[v]!['_pendente'], true);
    expect(caixa.atrasoSeg(), greaterThanOrEqualTo(0));
    caixa.simularOffline = false;
    await caixa.enviarFila();
    expect(caixa.fila, isEmpty);
    expect(caixa.vendas[v]!['_pendente'], isNull);
    final s = await cCaixa.from('v3_vendas').select('id').eq('loja_id', lojaTeste).eq('id', v);
    expect(s.length, 1);
  });

  test('Vigia: manifesto do aparelho = manifesto do servidor (mesmo hash)', () async {
    await caixa.carregar();
    final r = await caixa.sinal({'de': diaSP(), 'em_dia': false});
    final hoje = diaSP();
    final srv = Linha.from((r['dias'] as Map)[hoje] as Map);
    final local = Loja.manifestoLocal(caixa.vendas.values.where((v) => diaSP(v['criado_em']) == hoje))[hoje];
    expect(Loja.manifestosIguais(local, srv), isTrue, reason: 'local=$local servidor=$srv');
  });

  test('Vigia: venda que se perdeu da fila é reenviada da cópia do aparelho', () async {
    caixa.simularOffline = true;
    final v = novoId();
    caixa.enfileirar('venda', {'id': v, 'total': 3.99, 'forma': 'cartao', 'criado_em': agoraIso()});
    vendasDoTeste.add(v);
    await caixa.perderFila(); // simula a fila apagada antes de subir
    caixa.simularOffline = false;
    final r = await caixa.vigiar();
    expect(r, isNotNull);
    expect(r!.reenviadas, greaterThanOrEqualTo(1));
    await caixa.enviarFila();
    await esperar(() => !caixa.fila.any((o) => (o['dados'] as Map)['id'] == v), oque: 'fila esvaziar');
    final s = await cCaixa.from('v3_vendas').select('id').eq('loja_id', lojaTeste).eq('id', v);
    expect(s.length, 1, reason: 'servidor recebeu a venda reenviada');
  });

  test('Vigia: venda que sumiu do aparelho é baixada do servidor; "Reenviar tudo" fica em dia', () async {
    final v = vendasDoTeste.first;
    caixa.esquecerVenda(v);
    expect(caixa.vendas[v], isNull);
    final r = await caixa.vigiar();
    expect(r!.baixadas, greaterThanOrEqualTo(1));
    expect(caixa.vendas[v], isNotNull);
    final tudo = await caixa.reenviarTudo();
    expect(tudo, isNotNull);
    expect(caixa.fila, isEmpty);
  });

  test('Atualização obrigatória: linha de versão do Banca existe e minima maior bloqueia', () async {
    expect(caixa.versao.containsKey('banca-android'), isTrue);
    expect(caixa.fase, Fase.pronto);
    final teste = Loja(db: Banco(NativeDatabase.memory()), cliente: cCaixa, loja: lojaTeste, plataforma: 'android', chaveVersao: 'banca-android');
    teste.aplicarVersoes([{'plataforma': 'banca-android', 'minima': 99999, 'atual': 99999, 'nome_atual': '9.9.9', 'url': null}]);
    expect(teste.fase, Fase.bloqueadoVersao);
    teste.dispose();
  });

  test('Atualização obrigatória: a fila deste aparelho termina de subir antes de travar (nenhuma venda se perde)', () async {
    caixa.simularOffline = true;
    final v = novoId();
    caixa.enfileirar('venda', {'id': v, 'total': 2.5, 'forma': 'dinheiro', 'criado_em': agoraIso()});
    vendasDoTeste.add(v);
    expect(caixa.pendentesEnvio, greaterThanOrEqualTo(1));
    caixa.aplicarVersoes([{'plataforma': 'banca-android', 'minima': 99999, 'atual': 99999, 'nome_atual': '9.9.9', 'url': null}]);
    expect(caixa.fase, Fase.bloqueadoVersao);
    expect(caixa.podeEnviar, isTrue);
    caixa.simularOffline = false;
    await caixa.enviarFila();
    await esperar(() => !caixa.fila.any((o) => (o['dados'] as Map)['id'] == v), oque: 'fila esvaziar travado');
    final s = await cCaixa.from('v3_vendas').select('id').eq('loja_id', lojaTeste).eq('id', v);
    expect(s.length, 1, reason: 'venda subiu mesmo com o app travado pela versão');
    caixa.fase = Fase.pronto;
    await caixa.checarVersao();
    expect(caixa.fase, Fase.pronto, reason: 'linha real do servidor não trava 1.2.0');
  });

  test('Publicar versão: sem a chave certa o servidor recusa (ninguém força versão pelo app)', () async {
    Future<String> tentar(SupabaseClient c, String plat) async {
      try {
        await c.rpc('v3_publicar_versao', params: {'p_chave': 'errada', 'p_plataforma': plat, 'p_code': 99999, 'p_nome': 'x'});
        return 'ok';
      } on PostgrestException catch (e) {
        return e.message;
      }
    }
    expect(await tentar(cCaixa, 'banca-android'), isNot('ok'));
    final chave = File('$segredos/controle-vendas/supabase-publishable.key').readAsStringSync().trim();
    final anon = SupabaseClient(url, chave, authOptions: const AuthClientOptions(autoRefreshToken: false));
    expect(await tentar(anon, 'banca-android'), contains('sem_acesso'));
    expect(await tentar(anon, 'android'), contains('sem_acesso'));
  });

  test('Promoção: Admin aplica preço promocional e o Caixa vende pelo preço da promoção', () async {
    final preco = n(admin.produtos[pid]!['preco'])!;
    final promo = arredondar(preco * 0.85);
    admin.enfileirar('promocao', {'produto_id': pid, 'preco': promo < preco ? promo : preco - 0.5, 'dias': 1});
    await admin.enviarFila();
    expect(admin.fila, isEmpty);
    await esperar(() => caixa.produtos[pid] != null && promoAtiva(caixa.produtos[pid]!), oque: 'promoção chegar no Caixa');
    expect(precoVenda(caixa.produtos[pid]!), lessThan(preco));
    // Caixa não aplica promoção
    caixa.enfileirar('promocao', {'produto_id': pid, 'preco': 0.49, 'dias': 1});
    await caixa.enviarFila();
    expect(caixa.fila.single['erro'], 'Só o Admin pode fazer isso.');
    caixa.descartarOp(caixa.fila.single['id']);
    admin.enfileirar('promocao', {'produto_id': pid, 'preco': null});
    await admin.enviarFila();
  });

  test('Calendário: totais por dia do servidor = soma das vendas ativas (todo o histórico); semana, mês, ano e total geral', () async {
    await caixa.enviarFila();
    final r = await caixa.vendasPorDia();
    expect(r.doServidor, isTrue);
    final cal = Calendario.deLinhas(r.dias);
    // conta na mão, baixando todas as vendas ativas em páginas
    final porDia = <String, (int, int)>{};
    for (var de = 0;; de += 1000) {
      final pg = await cCaixa.from('v3_vendas').select('id,total,criado_em').eq('loja_id', lojaTeste).eq('excluido', false).order('id').range(de, de + 999);
      for (final v in pg) {
        final d = diaSP(v['criado_em'] as String);
        final a = porDia[d] ?? (0, 0);
        porDia[d] = (a.$1 + 1, a.$2 + ((v['total'] as num) * 100).round());
      }
      if (pg.length < 1000) break;
    }
    final nTot = porDia.values.fold<int>(0, (s, x) => s + x.$1);
    final cTot = porDia.values.fold<int>(0, (s, x) => s + x.$2);
    expect(nTot, greaterThan(7000));
    expect(cal.geral.n, nTot);
    expect((cal.geral.total * 100).round(), cTot);
    expect(cal.dias.length, porDia.length);
    for (final e in porDia.entries) {
      expect(cal.dia(e.key).n, e.value.$1, reason: e.key);
      expect((cal.dia(e.key).total * 100).round(), e.value.$2, reason: e.key);
    }
    // mês, semana, ano conferidos contra a soma dos dias
    final hoje = dataDe(diaSP());
    final m = cal.mes(hoje.year, hoje.month);
    final esperadoMes = porDia.entries.where((e) => e.key.startsWith(diaSP().substring(0, 7))).fold<int>(0, (s, e) => s + e.value.$2);
    expect((m.total * 100).round(), esperadoMes);
    final dom = inicioSemana(hoje);
    final diasSem = [for (var k = 0; k < 7; k++) diaDe(dom.add(Duration(days: k)))];
    expect((cal.semana(dom).total * 100).round(), diasSem.fold<int>(0, (s, d) => s + (porDia[d]?.$2 ?? 0)));
    expect((cal.ano(hoje.year).total * 100).round(), porDia.entries.where((e) => e.key.startsWith('${hoje.year}-')).fold<int>(0, (s, e) => s + e.value.$2));
    // lista do dia: mesma soma que o calendário
    final diasComVenda = porDia.keys.toList()..sort();
    for (final d in [diasComVenda.first, diasComVenda[diasComVenda.length ~/ 2], diasComVenda.last]) {
      final vs = await caixa.vendasDoDia(d);
      expect(vs.length, porDia[d]!.$1, reason: d);
      expect(vs.fold<int>(0, (s, v) => s + ((v['total'] as num) * 100).round()), porDia[d]!.$2, reason: d);
    }
  });
}
