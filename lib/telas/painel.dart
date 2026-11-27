import 'package:material_ui/material_ui.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/app.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';
import 'graficos.dart';

/// Painel do PC (Admin): o dia em números, por hora, mais vendidos, encomendas, promoções e aparelhos.
class TelaPainel extends StatelessWidget {
  const TelaPainel({super.key});
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final w = MediaQuery.sizeOf(context).width;
    final hoje = diaSP();
    final semanaPassada = diaSP(DateTime.now().subtract(const Duration(days: 7)));
    final r = l.resumoDia(hoje);
    final rp = l.resumoDia(semanaPassada);
    final vendasHoje = l.vendas.values.where((v) => v['excluido'] != true && diaSP(v['criado_em']) == hoje).toList();
    final porHora = List<double>.filled(24, 0);
    for (final v in vendasHoje) {
      porHora[emSP(DateTime.parse(v['criado_em'])).hour] += n0(v['total']);
    }
    var h0 = porHora.indexWhere((x) => x > 0);
    var h1 = porHora.lastIndexWhere((x) => x > 0);
    if (h0 < 0) {
      h0 = 7;
      h1 = 18;
    }
    final idsHoje = vendasHoje.map((v) => v['id']).toSet();
    final top = <String, (String, double, double)>{};
    for (final i in l.itens.values.where((i) => idsHoje.contains(i['venda_id']))) {
      final k = (i['produto_id'] ?? i['nome']) as String;
      final a = top[k];
      top[k] = (i['nome'] as String, (a?.$2 ?? 0) + n0(i['quantidade']), (a?.$3 ?? 0) + n0(i['total']));
    }
    final topL = top.values.toList()..sort((a, b) => b.$3.compareTo(a.$3));
    final abertas = l.encomendas.values.where((e) => e['excluido'] != true && ['pendente', 'separando', 'pronta'].contains(e['status'])).toList()
      ..sort((a, b) => (a['data_entrega'] ?? '9').compareTo(b['data_entrega'] ?? '9'));
    final novasPromo = l.promocoes.values.where((p) => p['status'] == 'nova').length;
    final baixo = ativos(l.produtos).where((p) {
      final c = l.custos[p['id']];
      return c != null && n(p['estoque_minimo']) != null && n0(c['estoque']) <= n0(p['estoque_minimo']);
    }).toList();
    final variacao = rp.total > 0 ? (r.total / rp.total - 1) * 100 : null;
    final cols = w >= 1300 ? 4 : 2;

    return ListView(key: const Key('painel'), padding: const EdgeInsets.fromLTRB(24, 20, 24, 30), children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Hoje', style: titulo(28)), Text(hojeTxt(), style: const TextStyle(color: Cores.sub))])),
        const StatusSync(claro: false),
      ]),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.3,
        children: [
          Kpi('Vendido hoje', brl(r.total), detalhe: variacao == null ? 'semana passada ${brl(rp.total)}' : '${variacao >= 0 ? '▲' : '▼'} ${pct(variacao.abs())} vs. mesmo dia semana passada', corDetalhe: (variacao ?? 0) >= 0 ? Cores.ok : Cores.erro),
          Kpi('Vendas', '${r.n}', detalhe: r.n > 0 ? 'ticket médio ${brl(r.total / r.n)}' : null),
          Kpi('Lucro${r.estimado ? ' (estimado)' : ''}', brl(r.lucro), cor: Cores.ok),
          Kpi('Na fila', '${l.fila.where((o) => o['erro'] == null).length}', detalhe: l.online ? 'online' : 'sem internet'),
        ],
      ),
      const SizedBox(height: 12),
      Cartao(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Vendas por hora', style: titulo(17)),
        const SizedBox(height: 8),
        GraficoBarras(
          rotulos: [for (var h = h0; h <= h1; h++) '${h}h'],
          valores: [for (var h = h0; h <= h1; h++) porHora[h]],
          destaque: emSP(DateTime.now()).hour - h0,
        ),
      ])),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _bloco(w, 'Mais vendidos hoje', [
          for (final t in topL.take(8)) _linha('${emoji(t.$1)} ${t.$1}', '${numero(t.$2)} · ${brl(t.$3)}'),
          if (topL.isEmpty) const Text('Nenhuma venda com item ainda.', style: TextStyle(color: Cores.sub)),
        ]),
        _bloco(w, 'Encomendas abertas (${abertas.length})', [
          for (final e in abertas.take(8)) _linha('${e['cliente'] ?? 'Cliente'}', '${(e['data_entrega'] as String?)?.isNotEmpty == true ? dataCurta((e['data_entrega'] as String).substring(0, 10)) : 'sem data'} · ${e['status']}'),
          if (abertas.isEmpty) const Text('Nenhuma.', style: TextStyle(color: Cores.sub)),
          TextButton(onPressed: () => CascaState.de(context)?.ir(Tela.encomendas), child: const Text('Ver encomendas')),
        ]),
        _bloco(w, 'Atenção', [
          _linha('Promoções sugeridas', '$novasPromo'),
          _linha('Estoque baixo', '${baixo.length}'),
          for (final p in baixo.take(5)) Text('• ${p['nome']}', style: const TextStyle(fontSize: 13, color: Cores.alerta)),
          TextButton(onPressed: () => CascaState.de(context)?.ir(Tela.promocoes), child: const Text('Ver promoções')),
        ]),
        _bloco(w, 'Aparelhos', [
          for (final a in l.aparelhos.values.where((a) => a['bloqueado'] != true).take(8))
            _linha(
              '${a['nome']}${a['operador'] != null ? ' · ${a['operador']}' : ''}',
              n0(a['pendentes']) > 0 || n0(a['faltando_servidor']) > 0
                  ? '⚠ ${a['pendentes']} na fila'
                  : (a['sync_em'] != null ? 'ok ${haQuanto(a['sync_em'])}' : '—'),
            ),
        ]),
      ]),
    ]);
  }

  Widget _bloco(double w, String t, List<Widget> filhos) => SizedBox(
        width: w >= 1300 ? (w - 260 - 48 - 36) / 4 : (w >= 900 ? (w - 260 - 48 - 12) / 2 : w - 48),
        child: Cartao(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titulo(17)), const SizedBox(height: 6), ...filhos])),
      );

  Widget _linha(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [Expanded(child: Text(a, overflow: TextOverflow.ellipsis)), Text(b, style: const TextStyle(fontWeight: FontWeight.w600))]),
      );
}
