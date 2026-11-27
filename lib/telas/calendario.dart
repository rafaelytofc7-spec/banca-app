import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../nucleo/calendario.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';

enum Vista { mes, semana, ano }

/// "R$ 532" / "R$ 1,6 mil" para caber na grade do mês.
String brlCurto(double v) {
  if (v >= 1000) return 'R\$ ${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1).replaceAll('.', ',')} mil';
  return 'R\$ ${v.round()}';
}

/// Calendário de vendas: mês (grade), semana, ano e as médias. Caixa e Admin veem (só faturamento, sem custo).
class TelaCalendario extends StatefulWidget {
  const TelaCalendario({super.key});
  @override
  State<TelaCalendario> createState() => _TelaCalendarioState();
}

class _TelaCalendarioState extends State<TelaCalendario> {
  Vista vista = Vista.mes;
  late DateTime ref; // um dia dentro do mês/ano mostrado
  Calendario? cal;
  bool doServidor = true, carregando = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    ref = dataDe(diaSP());
    WidgetsBinding.instance.addPostFrameCallback((_) => carregar());
    timer = Timer.periodic(const Duration(minutes: 2), (_) => carregar());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> carregar() async {
    if (!mounted || carregando) return;
    setState(() => carregando = true);
    final r = await context.lojaSemOuvir.vendasPorDia();
    if (!mounted) return;
    setState(() {
      cal = Calendario.deLinhas(r.dias);
      doServidor = r.doServidor;
      carregando = false;
    });
  }

  void mover(int passo) => setState(() {
        switch (vista) {
          case Vista.mes:
          case Vista.semana:
            ref = DateTime.utc(ref.year, ref.month + passo, 1);
          case Vista.ano:
            ref = DateTime.utc(ref.year + passo, 1, 1);
        }
      });

  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final pad = EdgeInsets.fromLTRB(largo ? 24 : 12, 10, largo ? 24 : 12, 24);
    final titulo_ = switch (vista) {
      Vista.ano => '${ref.year}',
      _ => '${nomesMes[ref.month - 1][0].toUpperCase()}${nomesMes[ref.month - 1].substring(1)} ${ref.year}',
    };
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Calendário de vendas') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Calendário de vendas', style: titulo(28))])),
      Expanded(
        child: RefreshIndicator(
          onRefresh: carregar,
          child: ListView(key: const Key('calendario'), padding: pad, children: [
            Row(children: [
              Expanded(
                child: SegmentedButton<Vista>(
                  key: const Key('cal-vista'),
                  segments: const [
                    ButtonSegment(value: Vista.mes, label: Text('Mês')),
                    ButtonSegment(value: Vista.semana, label: Text('Semanas')),
                    ButtonSegment(value: Vista.ano, label: Text('Ano')),
                  ],
                  selected: {vista},
                  onSelectionChanged: (s) => setState(() => vista = s.first),
                  showSelectedIcon: false,
                ),
              ),
              IconButton(key: const Key('cal-atualizar'), tooltip: 'Atualizar', onPressed: carregando ? null : carregar, icon: const Icon(Icons.refresh)),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              IconButton.filledTonal(key: const Key('cal-anterior'), onPressed: () => mover(-1), icon: const Icon(Icons.chevron_left)),
              Expanded(child: Text(titulo_, key: const Key('cal-titulo'), textAlign: TextAlign.center, style: titulo(22))),
              IconButton.filledTonal(key: const Key('cal-proximo'), onPressed: () => mover(1), icon: const Icon(Icons.chevron_right)),
            ]),
            if (!doServidor)
              const Padding(padding: EdgeInsets.only(top: 6), child: Text('Sem internet: mostrando só as vendas guardadas neste aparelho (últimas semanas).', style: TextStyle(color: Cores.alerta))),
            const SizedBox(height: 10),
            if (cal != null) ...[_totalGeral(cal!), const SizedBox(height: 10)],
            if (cal == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else
              ...switch (vista) {
                Vista.mes => _mes(context, cal!, largo),
                Vista.semana => _semanas(context, cal!),
                Vista.ano => _ano(context, cal!),
              },
          ]),
        ),
      ),
    ]);
  }

  // ---------- soma total ----------
  Widget _totalGeral(Calendario c) {
    final g = c.geral;
    final p = c.primeiroDia;
    return Container(
      key: const Key('total-geral'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Cores.berinjela, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Soma total${p != null ? ' desde o início (${dataCurta(p)}/${p.substring(0, 4)})' : ' desde o início'}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(brl(g.total), key: const Key('total-geral-valor'), style: titulo(30, peso: FontWeight.w800, cor: Colors.white))),
            Text('${numero(g.n.toDouble(), 0)} vendas · ticket médio ${brl(g.ticket)} · ${g.dias} dias com venda', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ]),
        ),
        const Icon(Icons.savings_outlined, color: Cores.lima, size: 34),
      ]),
    );
  }

  Widget _somaDestaque(String rotulo, Tot t, {Key? key}) => Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: Cores.tangerina, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(child: Text(rotulo, style: titulo(16, cor: Colors.white))),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(brl(t.total), style: titulo(24, peso: FontWeight.w800, cor: Colors.white)),
            Text('${numero(t.n.toDouble(), 0)} vendas', style: const TextStyle(color: Colors.white, fontSize: 12)),
          ]),
        ]),
      );

  // ---------- médias ----------
  Widget _medias(List<(String, String, String?)> itens, {Key? key}) => LayoutBuilder(
        key: key,
        builder: (c, bx) {
          final cols = bx.maxWidth >= 900 ? 5 : (bx.maxWidth >= 560 ? 3 : 2);
          final w = (bx.maxWidth - (cols - 1) * 8) / cols;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (r, v, d) in itens) SizedBox(width: w, height: 92, child: Kpi(r, v, detalhe: d)),
          ]);
        },
      );

  List<Widget> _mes(BuildContext context, Calendario c, bool largo) {
    final a = ref.year, m = ref.month;
    final t = c.mes(a, m);
    final hoje = diaSP();
    final primeiro = DateTime.utc(a, m, 1);
    final vazios = primeiro.weekday % 7;
    final nd = diasNoMes(a, m);
    var maxDia = 0.0;
    for (var d = 1; d <= nd; d++) {
      final x = c.dia(diaDe(DateTime.utc(a, m, d)));
      if (x.total > maxDia) maxDia = x.total;
    }
    final celulas = <Widget>[
      for (var i = 0; i < vazios; i++) const SizedBox.shrink(),
      for (var d = 1; d <= nd; d++) _celula(context, diaDe(DateTime.utc(a, m, d)), c, maxDia, hoje, largo),
    ];
    return [
      _somaDestaque('Soma de ${nomesMes[m - 1]}', t, key: const Key('soma-mes')),
      const SizedBox(height: 8),
      _medias(key: const Key('medias-mes'), [
        ('Total do mês', brl(t.total), '${t.n} vendas'),
        ('Ticket médio do mês', brl(t.ticket), 'valor médio por venda'),
        ('Média por dia', brl(t.mediaDia), '${t.dias} dia(s) com venda'),
        ('Média por semana', brl(c.mediaSemanaNoMes(a, m)), 'no mês'),
        ('Vendas por dia', t.dias > 0 ? numero(t.n / t.dias, 1) : '—', 'em média'),
      ]),
      const SizedBox(height: 12),
      Cartao(
        padding: const EdgeInsets.all(10),
        child: Column(children: [
          Row(children: [for (final s in diasSemana) Expanded(child: Center(child: Text(s, style: const TextStyle(fontSize: 12, color: Cores.sub, fontWeight: FontWeight.w600))))]),
          const SizedBox(height: 6),
          GridView.count(
            key: const Key('grade-mes'),
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: largo ? 1.5 : 0.62,
            children: celulas,
          ),
        ]),
      ),
      const SizedBox(height: 8),
      const Text('Toque num dia para ver cada venda. Só vendas ativas, dias no horário de Brasília.', style: TextStyle(fontSize: 12, color: Cores.sub)),
    ];
  }

  Widget _celula(BuildContext context, String dia, Calendario c, double maxDia, String hoje, bool largo) {
    final x = c.dia(dia);
    final intensidade = maxDia > 0 ? (x.total / maxDia) : 0.0;
    final futuro = dia.compareTo(hoje) > 0;
    final cor = x.n == 0 ? Colors.white : Color.lerp(const Color(0xFFEFE9FB), Cores.berinjela, intensidade * 0.9)!;
    final escuro = intensidade > 0.5;
    return Material(
      color: cor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: Key('dia-$dia'),
        borderRadius: BorderRadius.circular(10),
        onTap: futuro ? null : () => abrirDia(context, dia),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: dia == hoje ? Cores.tangerina : Colors.black12, width: dia == hoje ? 2 : 1)),
          padding: const EdgeInsets.all(4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${int.parse(dia.substring(8))}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: escuro ? Colors.white : (futuro ? Colors.black26 : Cores.tinta))),
            const Spacer(),
            if (x.n > 0)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(largo ? brl(x.total) : brlCurto(x.total), style: titulo(largo ? 14 : 12, peso: FontWeight.w700, cor: escuro ? Colors.white : Cores.tinta)),
                  Text('${x.n} venda${x.n == 1 ? '' : 's'}', style: TextStyle(fontSize: 10, color: escuro ? Colors.white70 : Cores.sub)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _semanas(BuildContext context, Calendario c) {
    final a = ref.year, m = ref.month;
    final hoje = dataDe(diaSP());
    final semanas = c.semanasDoMes(a, m).where((s) => !s.isAfter(hoje)).toList().reversed.toList();
    final t = c.mes(a, m);
    return [
      _somaDestaque('Soma de ${nomesMes[m - 1]} (todas as semanas)', t, key: const Key('soma-semanas')),
      const SizedBox(height: 8),
      _medias(key: const Key('medias-semana'), [
        ('Média por semana', brl(c.mediaSemanaNoMes(a, m)), 'em ${nomesMes[m - 1]}'),
        ('Ticket médio', brl(t.ticket), 'no mês'),
        ('Média por dia', brl(t.mediaDia), 'no mês'),
      ]),
      const SizedBox(height: 10),
      for (final s in semanas) ...[_semana(context, c, s), const SizedBox(height: 8)],
      const Text('Semanas de domingo a sábado (inteiras, mesmo quando começam no mês anterior).', style: TextStyle(fontSize: 12, color: Cores.sub)),
    ];
  }

  Widget _semana(BuildContext context, Calendario c, DateTime dom) {
    final t = c.semana(dom);
    final sab = dom.add(const Duration(days: 6));
    final dias = [for (var i = 0; i < 7; i++) dom.add(Duration(days: i))];
    var maxDia = 0.0;
    for (final d in dias) {
      final x = c.dia(diaDe(d));
      if (x.total > maxDia) maxDia = x.total;
    }
    return Cartao(
      key: Key('semana-${diaDe(dom)}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${dataCurta(diaDe(dom))} a ${dataCurta(diaDe(sab))}', style: titulo(16))),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('soma da semana', style: TextStyle(fontSize: 10, color: Cores.sub)),
            Text(brl(t.total), key: Key('soma-semana-${diaDe(dom)}'), style: titulo(18, peso: FontWeight.w800, cor: Cores.tangerina)),
          ]),
        ]),
        Text('${t.n} vendas · ticket médio ${brl(t.ticket)} · média por dia ${brl(t.mediaDia)} (${t.dias} dia${t.dias == 1 ? '' : 's'})', style: const TextStyle(fontSize: 12, color: Cores.sub)),
        const SizedBox(height: 8),
        Row(children: [
          for (final (i, d) in dias.indexed)
            Expanded(
              child: InkWell(
                onTap: c.dia(diaDe(d)).n == 0 ? null : () => abrirDia(context, diaDe(d)),
                child: Column(children: [
                  SizedBox(
                    height: 46,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: maxDia > 0 ? (c.dia(diaDe(d)).total / maxDia).clamp(0.04, 1.0) : 0.04,
                        child: Container(width: 14, decoration: BoxDecoration(color: Cores.berinjela, borderRadius: BorderRadius.circular(4))),
                      ),
                    ),
                  ),
                  Text(diasSemana[i], style: const TextStyle(fontSize: 10, color: Cores.sub)),
                  FittedBox(child: Text(c.dia(diaDe(d)).n > 0 ? brlCurto(c.dia(diaDe(d)).total) : '—', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600))),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }

  List<Widget> _ano(BuildContext context, Calendario c) {
    final a = ref.year;
    final t = c.ano(a);
    final meses = [for (var m = 1; m <= 12; m++) (m, c.mes(a, m))];
    final maxM = meses.fold<double>(0, (s, x) => x.$2.total > s ? x.$2.total : s);
    return [
      _somaDestaque('Soma de $a', t, key: const Key('soma-ano')),
      const SizedBox(height: 8),
      _medias(key: const Key('medias-ano'), [
        ('Total do ano', brl(t.total), '${t.n} vendas'),
        ('Média por mês', brl(c.mediaMesNoAno(a)), 'meses com venda'),
        ('Ticket médio', brl(t.ticket), 'no ano'),
        ('Média por dia', brl(t.mediaDia), '${t.dias} dia(s) com venda'),
      ]),
      const SizedBox(height: 10),
      for (final (m, x) in meses)
        if (x.n > 0 ||
            (DateTime.utc(a, m, 1).isBefore(dataDe(diaSP()).add(const Duration(days: 1))) &&
                (c.primeiroDia == null || '$a-${m.toString().padLeft(2, '0')}'.compareTo(c.primeiroDia!.substring(0, 7)) >= 0)))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Cartao(
              key: Key('mes-$a-$m'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onTap: () => setState(() {
                ref = DateTime.utc(a, m, 1);
                vista = Vista.mes;
              }),
              child: Row(children: [
                SizedBox(width: 44, child: Text(nomesMesCurto[m - 1], style: titulo(15))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(value: maxM > 0 ? x.total / maxM : 0, minHeight: 10, color: Cores.berinjela, backgroundColor: Cores.fundo),
                    ),
                    const SizedBox(height: 4),
                    Text(x.n > 0 ? '${x.n} vendas · ticket ${brl(x.ticket)} · ${brl(x.mediaDia)}/dia' : 'sem vendas', style: const TextStyle(fontSize: 12, color: Cores.sub)),
                  ]),
                ),
                const SizedBox(width: 10),
                Text(brl(x.total), style: titulo(16, peso: FontWeight.w700)),
              ]),
            ),
          ),
    ];
  }
}

/// Lista de vendas de um dia (hora, valor, forma, operador).
Future<void> abrirDia(BuildContext context, String dia) async {
  final l = context.lojaSemOuvir;
  final futuro = l.vendasDoDia(dia);
  final largo = MediaQuery.sizeOf(context).width >= 900;
  final conteudo = FutureBuilder<List<Linha>>(
    future: futuro,
    builder: (c, s) {
      if (!s.hasData) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
      final vs = s.data!;
      final total = vs.fold<double>(0, (a, v) => a + n0(v['total']));
      final porForma = <String, double>{};
      for (final v in vs) {
        porForma[rotuloForma(v['forma'])] = (porForma[rotuloForma(v['forma'])] ?? 0) + n0(v['total']);
      }
      return Column(key: const Key('dia-vendas'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${dataCurta(dia)}/${dia.substring(0, 4)} · ${diasSemana[dataDe(dia).weekday % 7]}', style: titulo(20)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: Cores.tangerina, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Text('Soma do dia', style: titulo(15, cor: Colors.white)),
                const Spacer(),
                Text(brl(total), key: const Key('soma-dia'), style: titulo(22, peso: FontWeight.w800, cor: Colors.white)),
              ]),
            ),
            const SizedBox(height: 6),
            Text('${vs.length} vendas · ${brl(total)} · ticket médio ${brl(vs.isEmpty ? null : total / vs.length)}', key: const Key('dia-resumo'), style: titulo(15, peso: FontWeight.w600)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [for (final e in porForma.entries) Chip(visualDensity: VisualDensity.compact, label: Text('${e.key} ${brl(e.value)}'))]),
          ]),
        ),
        const Divider(height: 1),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: vs.length,
            itemBuilder: (c, i) {
              final v = vs[i];
              return ListTile(
                dense: true,
                leading: Text(horaSP(v['criado_em']), style: titulo(14)),
                title: Text(brl(n0(v['total'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([
                  rotuloForma(v['forma']),
                  (v['operador'] as String?)?.isNotEmpty == true ? v['operador'] : (v['origem'] == 'app_antigo' || v['origem'] == 'app_v2' ? 'app antigo' : 'sem nome'),
                  if (v['tem_itens'] == true) 'com itens',
                  if (v['_pendente'] == true) 'na fila',
                ].join(' · ')),
              );
            },
          ),
        ),
      ]);
    },
  );
  if (largo) {
    await showDialog<void>(context: context, builder: (d) => Dialog(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 700), child: conteudo)));
  } else {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (d) => ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(d).height * 0.85), child: conteudo));
  }
}
