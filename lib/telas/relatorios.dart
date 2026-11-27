import 'package:material_ui/material_ui.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';
import 'graficos.dart';

/// Relatório diário (gerado no servidor às 00:10 para o dia anterior; Admin pode gerar na hora).
class TelaRelatorios extends StatefulWidget {
  const TelaRelatorios({super.key});
  @override
  State<TelaRelatorios> createState() => _TelaRelatoriosState();
}

class _TelaRelatoriosState extends State<TelaRelatorios> {
  String? dia;
  bool ocupado = false;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final dias = l.relatorios.keys.toList()..sort((a, b) => b.compareTo(a));
    final atual = dia ?? (dias.isEmpty ? null : dias.first);
    final r = atual == null ? null : l.relatorios[atual];
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Relatórios') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Relatórios', style: titulo(28))])),
      Expanded(
        child: ListView(padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 24), children: [
          Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final d in dias.take(14))
                    Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(key: Key('dia-$d'), label: Text(dataCurta(d)), selected: d == atual, onSelected: (_) => setState(() => dia = d))),
                ]),
              ),
            ),
            if (l.admin)
              FilledButton.tonalIcon(
                key: const Key('relatorio-hoje'),
                onPressed: ocupado
                    ? null
                    : () async {
                        setState(() => ocupado = true);
                        try {
                          await l.relatorioAgora();
                          setState(() => dia = diaSP());
                        } catch (e) {
                          if (context.mounted) context.aviso('$e', erro: true);
                        }
                        if (mounted) setState(() => ocupado = false);
                      },
                icon: const Icon(Icons.bolt),
                label: Text(ocupado ? 'Gerando…' : 'Hoje agora'),
              ),
          ]),
          const SizedBox(height: 10),
          if (r == null) const Vazio('O primeiro relatório sai à meia-noite e dez.', icone: Icons.calendar_month_outlined) else RelatorioDia(Linha.from(r['dados'] as Map)),
        ]),
      ),
    ]);
  }
}

class RelatorioDia extends StatelessWidget {
  const RelatorioDia(this.d, {super.key});
  final Linha d;
  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.sizeOf(context).width >= 700;
    final sp = Linha.from(d['semana_passada'] ?? const {});
    final porHora = Map<String, dynamic>.from(d['por_hora'] ?? const {});
    final horas = porHora.keys.map(int.parse).toList()..sort();
    final porForma = Map<String, dynamic>.from(d['por_forma'] ?? const {});
    final porOp = Map<String, dynamic>.from(d['por_operador'] ?? const {});
    final top = List<Map>.from(d['top_produtos'] ?? const []);
    final baixo = List<Map>.from(d['estoque_baixo'] ?? const []);
    final variacao = n0(sp['total']) > 0 ? (n0(d['total']) / n0(sp['total']) - 1) * 100 : null;
    final kpis = [
      Kpi('Vendas', '${d['vendas'] ?? 0}', detalhe: 'semana passada ${sp['vendas'] ?? 0}'),
      Kpi('Total', brl(n0(d['total'])), detalhe: variacao == null ? null : '${variacao >= 0 ? '▲' : '▼'} ${pct(variacao.abs())} vs. semana passada', corDetalhe: (variacao ?? 0) >= 0 ? Cores.ok : Cores.erro),
      Kpi('Lucro${d['lucro_estimado'] == true ? ' (estimado)' : ''}', brl(n0(d['lucro'])), cor: Cores.ok),
      Kpi('Ticket médio', brl(n0(d['ticket_medio']))),
    ];
    return Column(key: const Key('relatorio'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GridView.count(crossAxisCount: largo ? 4 : 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: largo ? 2.0 : 1.5, children: kpis),
      const SizedBox(height: 10),
      if (horas.isNotEmpty)
        Cartao(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Vendas por hora', style: titulo(16)),
          GraficoBarras(rotulos: [for (final h in horas) '${h}h'], valores: [for (final h in horas) n0(porHora['$h']['total'])]),
        ])),
      const SizedBox(height: 10),
      Cartao(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Formas de pagamento', style: titulo(16)),
        for (final e in porForma.entries) _linha(e.key == 'cartao' ? 'Cartão' : e.key, '${e.value['vendas']} · ${brl(n0(e.value['total']))}'),
        if (porOp.isNotEmpty) ...[const SizedBox(height: 8), Text('Por operador', style: titulo(16)), for (final e in porOp.entries.take(10)) _linha(e.key, '${e.value['vendas']} · ${brl(n0(e.value['total']))}')],
      ])),
      const SizedBox(height: 10),
      if (top.isNotEmpty)
        Cartao(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Mais vendidos', style: titulo(16)),
          for (final t in top) _linha('${t['nome']}', '${numero(n0(t['quantidade']))} · ${brl(n0(t['total']))} · lucro ${brl(n(t['lucro']))}'),
        ])),
      const SizedBox(height: 10),
      Cartao(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Estoque e encomendas', style: titulo(16)),
        _linha('Entradas', '${d['entradas']?['quantidade'] ?? 0} itens · ${brl(n0(d['entradas']?['total']))}'),
        _linha('Perdas', '${d['perdas']?['itens'] ?? 0} · ${brl(n0(d['perdas']?['custo']))}'),
        _linha('Encomendas amanhã', '${d['encomendas_amanha'] ?? 0}'),
        _linha('Encomendas atrasadas', '${d['encomendas_atrasadas'] ?? 0}'),
        _linha('Promoções sugeridas', '${d['promocoes_sugeridas'] ?? 0}'),
        for (final b in baixo) _linha('⚠ ${b['nome']}', 'estoque ${numero(n(b['estoque']))}'),
      ])),
    ]);
  }

  Widget _linha(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [Expanded(child: Text(a)), Text(b, style: const TextStyle(fontWeight: FontWeight.w600))]),
      );
}
