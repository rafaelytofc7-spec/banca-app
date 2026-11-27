import 'package:banca/nucleo/banco.dart';
import 'package:banca/nucleo/loja.dart';
import 'package:banca/nucleo/util.dart';
import 'package:banca/ui/app.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase/supabase.dart';

/// Loja local, sem servidor: tudo fica na fila (simulando "sem internet").
Future<Loja> lojaFalsa({String papel = 'caixa', String plataforma = 'android'}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final l = Loja(
    db: Banco(NativeDatabase.memory()),
    cliente: SupabaseClient('http://127.0.0.1:9', 'x', authOptions: const AuthClientOptions(autoRefreshToken: false)),
    loja: 'ensaio',
    plataforma: plataforma,
    versaoCode: 40200,
    chaveVersao: 'banca-$plataforma',
  );
  l.simularOffline = true;
  l.online = false;
  l.papel = papel;
  l.uid = '00000000-0000-0000-0000-000000000001';
  l.fase = Fase.pronto;
  final hoje = agoraIso();
  l.produtos['p1'] = {'id': 'p1', 'nome': 'Tomate', 'unidade': 'kg', 'preco': 8.99, 'ativo': true, 'excluido': false, 'estoque_minimo': 5};
  l.produtos['p2'] = {'id': 'p2', 'nome': 'Alface', 'unidade': 'un', 'preco': 3.49, 'ativo': true, 'excluido': false, 'preco_promocional': 2.99, 'promo_expira_em': DateTime.now().add(const Duration(days: 2)).toUtc().toIso8601String()};
  l.codigos['7890000000017'] = {'codigo': '7890000000017', 'produto_id': 'p2'};
  l.custos['p1'] = {'produto_id': 'p1', 'estoque': 2, 'custo_medio': 5.0, 'custo_ultimo': 5.2};
  l.fornecedores['f1'] = {'id': 'f1', 'nome': 'Fornecedor A', 'ativo': true, 'excluido': false};
  l.precosDiarios['${diaSP()}|p1|f1'] = {'dia': diaSP(), 'produto_id': 'p1', 'fornecedor_id': 'f1', 'quantidade': 10, 'valor': 52, 'custo_min': 5.2, 'custo_max': 5.2};
  l.promocoes['${diaSP()}|p1'] = {'dia': diaSP(), 'produto_id': 'p1', 'status': 'nova', 'preco_atual': 8.99, 'preco_sugerido': 7.49, 'margem_resultante': 30, 'motivos': [{'tipo': 'estoque_alto', 'texto': 'Estoque alto'}]};
  l.relatorios[diaSP()] = {'dia': diaSP(), 'dados': {'vendas': 2, 'total': 20, 'lucro': 7, 'ticket_medio': 10, 'por_hora': {'10': {'total': 20, 'vendas': 2}}, 'por_forma': {'pix': {'total': 20, 'vendas': 2}}, 'top_produtos': [{'nome': 'Tomate', 'quantidade': 2, 'total': 17.98, 'lucro': 7}], 'estoque_baixo': [{'nome': 'Tomate', 'estoque': 2}], 'semana_passada': {'total': 10, 'vendas': 1}}};
  l.aparelhos[l.uid!] = {'uid': l.uid, 'nome': 'Caixa 1', 'papel': papel, 'plataforma': plataforma, 'bloqueado': false, 'sync_em': hoje, 'pendentes': 0};
  l.vendas['v0'] = {'id': 'v0', 'total': 10.0, 'forma': 'pix', 'criado_em': hoje, 'excluido': false, 'custo_total': 6.0, 'tem_itens': true};
  l.itens['v0-1'] = {'id': 'v0-1', 'venda_id': 'v0', 'produto_id': 'p1', 'nome': 'Tomate', 'quantidade': 1, 'total': 10.0};
  return l;
}

Future<void> abrir(WidgetTester t, Loja l, {Size tamanho = const Size(420, 860)}) async {
  t.view.physicalSize = tamanho;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(BancaApp(loja: l));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Caixa: nome do operador não trava, venda rápida só com valor vai para a fila e o lucro do dia aparece', (t) async {
    final l = await lojaFalsa();
    await abrir(t, l);
    // pergunta quem está no caixa, mas dá para pular
    expect(find.byKey(const Key('nome-operador')), findsOneWidget);
    await t.tap(find.byKey(const Key('operador-agora-nao')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('lucro-dia')), findsOneWidget);
    for (final k in ['1', '2', '5', '0']) {
      await t.tap(find.byKey(Key('tecla-$k')));
    }
    await t.pump();
    expect(find.text('R\$ 12,50'), findsWidgets);
    await t.tap(find.text('Pix'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('registrar')));
    await t.tap(find.byKey(const Key('registrar')));
    await t.pumpAndSettle();
    final op = l.fila.firstWhere((o) => o['tipo'] == 'venda');
    expect((op['dados'] as Map)['total'], 12.5);
    expect((op['dados'] as Map)['forma'], 'pix');
    expect(l.vendas.values.where((v) => v['_pendente'] == true).length, 1);
  });

  testWidgets('Caixa não vê telas de Admin; Admin no PC abre no Painel e todas as telas abrem', (t) async {
    final c = await lojaFalsa();
    await abrir(t, c);
    await t.tap(find.byKey(const Key('operador-agora-nao')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nav-mais')));
    await t.pumpAndSettle();
    expect(find.text('Fornecedores'), findsNothing);
    expect(find.text('Preços por fornecedor'), findsNothing);

    await t.pumpWidget(const SizedBox());
    final a = await lojaFalsa(papel: 'admin', plataforma: 'windows');
    await abrir(t, a, tamanho: const Size(1400, 900));
    expect(find.byKey(const Key('painel')), findsOneWidget);
    for (final tela in ['produtos', 'chegou', 'encomendas', 'promocoes', 'precos', 'relatorios', 'fornecedores', 'contagem', 'ajustes', 'caixa', 'painel']) {
      await t.tap(find.byKey(Key('menu-$tela')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: tela);
    }
  });

  testWidgets('Admin aplica promoção sugerida e salva fornecedor', (t) async {
    final a = await lojaFalsa(papel: 'admin', plataforma: 'windows');
    await abrir(t, a, tamanho: const Size(1400, 900));
    await t.tap(find.byKey(const Key('menu-promocoes')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('aplicar-sugestao')));
    await t.pumpAndSettle();
    final op = a.fila.firstWhere((o) => o['tipo'] == 'promocao');
    expect((op['dados'] as Map)['preco'], 7.49);
    await t.tap(find.byKey(const Key('menu-fornecedores')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('novo-fornecedor')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('forn-nome')), 'Sítio B');
    await t.tap(find.byKey(const Key('forn-salvar')));
    await t.pumpAndSettle();
    expect(a.fila.any((o) => o['tipo'] == 'fornecedor' && (o['dados'] as Map)['nome'] == 'Sítio B'), isTrue);
  });

  testWidgets('Calendário: Caixa vê o mês, as semanas, o ano e a lista de vendas do dia', (t) async {
    final l = await lojaFalsa();
    await abrir(t, l);
    await t.tap(find.byKey(const Key('operador-agora-nao')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nav-mais')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('mais-calendario')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('grade-mes')), findsOneWidget);
    expect(find.byKey(const Key('total-geral')), findsOneWidget);
    expect(find.textContaining('desde o início'), findsOneWidget);
    expect(find.byKey(const Key('medias-mes')), findsOneWidget);
    expect(find.textContaining('R\$ 10,00'), findsWidgets);
    await t.ensureVisible(find.byKey(Key('dia-${diaSP()}')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key('dia-${diaSP()}')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('dia-resumo')), findsOneWidget);
    expect(find.byKey(const Key('soma-dia')), findsOneWidget);
    expect(find.textContaining('1 vendas · R\$ 10,00'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('soma-dia')), findsNothing);
    await t.drag(find.byKey(const Key('calendario')), const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.tap(find.text('Semanas'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('medias-semana')), findsOneWidget);
    expect(find.byKey(const Key('soma-semanas')), findsOneWidget);
    await t.tap(find.text('Ano'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('medias-ano')), findsOneWidget);
    expect(find.byKey(const Key('soma-ano')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Versão antiga: tela de atualização obrigatória', (t) async {
    final l = await lojaFalsa();
    l.versao = {'banca-android': {'plataforma': 'banca-android', 'minima': 99999, 'atual': 99999, 'nome_atual': '9.9', 'url': 'https://example.com/banca.apk'}};
    l.fase = Fase.bloqueadoVersao;
    await abrir(t, l);
    expect(find.byKey(const Key('nova-versao')), findsOneWidget);
    expect(find.byKey(const Key('registrar')), findsNothing);
  });

  testWidgets('Versão antiga com vendas na fila: espera subir antes de liberar "Atualizar agora"', (t) async {
    final l = await lojaFalsa();
    l.enfileirar('venda', {'id': 'vx', 'total': 5.0, 'forma': 'pix', 'criado_em': agoraIso()});
    l.versao = {'banca-android': {'plataforma': 'banca-android', 'minima': 99999, 'atual': 99999, 'nome_atual': '9.9', 'url': 'https://example.com/banca.apk'}};
    l.fase = Fase.bloqueadoVersao;
    l.online = true;
    t.view.physicalSize = const Size(420, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(BancaApp(loja: l));
    await t.pump(const Duration(milliseconds: 500)); // barra de "enviando" anima sem parar
    expect(find.byKey(const Key('nova-versao-fila')), findsOneWidget);
    expect(find.textContaining('Enviando 1 registro'), findsOneWidget);
    expect(t.widget<ButtonStyleButton>(find.ancestor(of: find.text('Atualizar agora'), matching: find.bySubtype<ButtonStyleButton>())).enabled, isFalse);
    // sem internet: libera e avisa que as vendas ficam guardadas
    l.online = false;
    l.notifyListeners();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('ficam guardados neste aparelho'), findsOneWidget);
    expect(t.widget<ButtonStyleButton>(find.ancestor(of: find.text('Atualizar agora'), matching: find.bySubtype<ButtonStyleButton>())).enabled, isTrue);
    expect(find.text('Baixar pelo navegador'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Calculadora e troco: conta vira total do troco, notas, falta, histórico; abre do Caixa com o total da venda', (t) async {
    final l = await lojaFalsa();
    l.operador = 'Ana';
    await abrir(t, l);
    // venda de 12,50 no caixa → abre a calculadora já com o total
    for (final k in ['1', '2', '5', '0']) {
      await t.tap(find.byKey(Key('tecla-$k')));
    }
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('abrir-calculadora')));
    await t.pumpAndSettle();
    expect(find.text('TOTAL DA VENDA'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('calc-resultado')));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('calc-resultado'))).data, 'R\$ 12,50');
    await t.ensureVisible(find.byKey(const Key('nota-20')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nota-20')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('troco-valor')));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('troco-valor'))).data, 'R\$ 7,50');
    // fecha: o carrinho/valor do Caixa continua lá
    await t.tap(find.byKey(const Key('calc-fechar')));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('total'))).data, 'R\$ 12,50');

    // pela navegação: soma de itens → o resultado já é o total do troco
    await t.tap(find.byKey(const Key('nav-mais')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('mais-calculadora')));
    await t.pumpAndSettle();
    Future<void> ver(Key k) async {
      for (var i = 0; i < 3 && find.byKey(k).evaluate().isEmpty; i++) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, 600));
        await t.pumpAndSettle();
      }
      await t.ensureVisible(find.byKey(k));
      await t.pumpAndSettle();
    }
    Future<void> teclas(String s) async {
      for (final k in s.split(' ')) {
        await t.ensureVisible(find.byKey(Key('calc-$k')));
        await t.tap(find.byKey(Key('calc-$k')));
        await t.pump();
      }
    }
    await teclas('8 , 9 9 + 3 , 4 9 + 0 , 1 + 0 , 2');
    await t.pumpAndSettle();
    await ver(const Key('calc-resultado'));
    expect(t.widget<Text>(find.byKey(const Key('calc-resultado'))).data, 'R\$ 12,78');
    await ver(const Key('calc-resultado'));
    expect(find.byKey(const Key('troco-total')), findsNothing, reason: 'no celular o total do troco é o próprio visor');
    await ver(const Key('nota-10'));
    await t.tap(find.byKey(const Key('nota-10')));
    await t.pumpAndSettle();
    expect(find.textContaining('falta R\$ 2,78'), findsOneWidget);
    await ver(const Key('nota-5'));
    await t.tap(find.byKey(const Key('nota-5')));
    await t.pumpAndSettle();
    await ver(const Key('troco-valor'));
    expect(t.widget<Text>(find.byKey(const Key('troco-valor'))).data, 'R\$ 2,22');
    expect(find.byKey(const Key('troco-notas')), findsOneWidget);
    // "=" grava a conta no histórico
    await teclas('=');
    await t.pumpAndSettle();
    // digitar o pago no teclado
    await ver(const Key('troco-pago'));
    await t.tap(find.byKey(const Key('troco-pago')));
    await t.pump();
    await teclas('2 0 , 5');
    await t.pumpAndSettle();
    await ver(const Key('troco-valor'));
    expect(t.widget<Text>(find.byKey(const Key('troco-valor'))).data, 'R\$ 7,72');
    await t.ensureVisible(find.byKey(const Key('novo-cliente')));
    await t.tap(find.byKey(const Key('novo-cliente')));
    await t.pumpAndSettle();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    // troco da venda (gravado ao fechar), a conta "=" e o troco do "Próximo cliente"
    expect(l.historicoCalc.itens.map((i) => i.troco ?? i.resultado).toList(), [772, 1278, 750]);
    await t.ensureVisible(find.byKey(const Key('calc-historico')));
    expect(find.text('Troco R\$ 7,72'), findsOneWidget);
    expect(find.text('apaga em 10 min'), findsNWidgets(3));
    await t.tap(find.byKey(const Key('historico-limpar')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    expect(l.historicoCalc.itens, isEmpty);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Sem membro: tela de ligar aparelho com código', (t) async {
    final l = await lojaFalsa();
    l.fase = Fase.precisaCodigo;
    await abrir(t, l);
    expect(find.byKey(const Key('ligar-codigo')), findsOneWidget);
  });
}
