import 'package:material_ui/material_ui.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';
import 'graficos.dart';

/// Custo diário por fornecedor (gráfico + comparação). Só Admin.
class TelaPrecos extends StatefulWidget {
  const TelaPrecos({super.key});
  @override
  State<TelaPrecos> createState() => _TelaPrecosState();
}

class _TelaPrecosState extends State<TelaPrecos> {
  String? produtoId;
  String termo = '';
  int dias = 30;

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final comPreco = l.precosDiarios.values.map((x) => x['produto_id']).toSet();
    final lista = buscar(ativos(l.produtos).where((p) => comPreco.contains(p['id'])).toList(), l.codigos, termo);
    final pad = EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 24);
    final p = produtoId == null ? null : l.produtos[produtoId];
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Preços por fornecedor') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Preços por fornecedor', style: titulo(28))])),
      Expanded(
        child: ListView(padding: pad, children: [
          TextField(key: const Key('busca-precos'), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Produto'), onChanged: (v) => setState(() => termo = v)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in lista.take(30)) ChoiceChip(key: Key('produto-precos-${x['id']}'), label: Text(x['nome']), selected: x['id'] == produtoId, onSelected: (_) => setState(() => produtoId = x['id'])),
          ]),
          if (lista.isEmpty) const Vazio('Os preços aparecem aqui depois das entradas de mercadoria com valor pago.', icone: Icons.show_chart),
          if (p != null) ..._detalhe(context, p),
        ]),
      ),
    ]);
  }

  List<Widget> _detalhe(BuildContext context, Linha p) {
    final l = context.loja;
    final inicio = DateTime.now().subtract(Duration(days: dias));
    final de = diaSP(inicio);
    final regs = l.precosDiarios.values.where((x) => x['produto_id'] == p['id'] && (x['dia'] as String).compareTo(de) >= 0).toList()
      ..sort((a, b) => (a['dia'] as String).compareTo(b['dia']));
    final porForn = <String, List<Linha>>{};
    for (final r in regs) {
      (porForn[r['fornecedor_id'] ?? ''] ??= []).add(r);
    }
    String nomeF(String id) => id.isEmpty ? 'Sem fornecedor' : (l.fornecedores[id]?['nome'] ?? 'Fornecedor removido');
    double idx(String dia) => DateTime.parse(dia).difference(DateTime.parse(de)).inDays.toDouble();
    final series = [
      for (final e in porForn.entries) Serie(nomeF(e.key), [for (final r in e.value) (idx(r['dia']), n0(r['valor']) / (n0(r['quantidade']) == 0 ? 1 : n0(r['quantidade'])))]),
    ];
    final comp = porForn.entries.map((e) {
      final q = e.value.fold<double>(0, (s, r) => s + n0(r['quantidade']));
      final v = e.value.fold<double>(0, (s, r) => s + n0(r['valor']));
      final ult = e.value.last;
      final mn = e.value.map((r) => n0(r['custo_min'])).reduce((a, b) => a < b ? a : b);
      return (nome: nomeF(e.key), medio: q > 0 ? v / q : null, ultimo: n0(ult['valor']) / (n0(ult['quantidade']) == 0 ? 1 : n0(ult['quantidade'])), minimo: mn, dia: ult['dia'] as String, qtd: q);
    }).toList()
      ..sort((a, b) => (a.medio ?? 1e9).compareTo(b.medio ?? 1e9));
    return [
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: Text('${emoji(p['nome'])} ${p['nome']}', style: titulo(20))),
        SegmentedButton<int>(
          segments: const [ButtonSegment(value: 30, label: Text('30 d')), ButtonSegment(value: 90, label: Text('90 d')), ButtonSegment(value: 180, label: Text('180 d'))],
          selected: {dias},
          onSelectionChanged: (s) => setState(() => dias = s.first),
          showSelectedIcon: false,
        ),
      ]),
      const SizedBox(height: 8),
      Cartao(key: const Key('grafico-precos'), child: series.isEmpty ? const Vazio('Sem compras no período.') : GraficoLinhas(series: series, rotuloX: (v) => dataCurta(diaSP(DateTime.parse(de).add(Duration(days: v.toInt(), hours: 12)))))),
      const SizedBox(height: 10),
      Cartao(
        key: const Key('comparacao-fornecedores'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Comparação no período', style: titulo(16)),
          const SizedBox(height: 6),
          for (final (i, c) in comp.indexed)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: i == 0 && comp.length > 1 ? const Icon(Icons.emoji_events, color: Cores.ok) : const Icon(Icons.local_shipping_outlined, color: Cores.sub),
              title: Text(c.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('médio ${brl(c.medio)} · mínimo ${brl(c.minimo)} · ${numero(c.qtd)} ${nomeUnidade(p['unidade'])} comprados'),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [Text(brl(c.ultimo), style: titulo(15)), Text('último ${dataCurta(c.dia)}', style: const TextStyle(fontSize: 11, color: Cores.sub))]),
            ),
        ]),
      ),
      const SizedBox(height: 10),
      Cartao(
        key: const Key('resumo-precos'),
        child: Text('Preço de venda atual ${brl(precoVenda(p))} · ${comp.isNotEmpty && comp.first.medio != null ? 'mais barato: ${comp.first.nome} (${brl(comp.first.medio)})' : ''}'),
      ),
    ];
  }
}
