import 'package:material_ui/material_ui.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';

/// Sugestões de promoção (geradas no servidor todo dia às 00:10): validade, produto parado, estoque alto. Só Admin.
class TelaPromocoes extends StatefulWidget {
  const TelaPromocoes({super.key});
  @override
  State<TelaPromocoes> createState() => _TelaPromocoesState();
}

class _TelaPromocoesState extends State<TelaPromocoes> {
  bool ocupado = false;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final dias = l.promocoes.values.map((p) => p['dia'] as String).toSet().toList()..sort();
    final ultimo = dias.isEmpty ? null : dias.last;
    final sugestoes = l.promocoes.values.where((p) => p['dia'] == ultimo && p['status'] == 'nova' && l.produtos[p['produto_id']] != null).toList();
    final ativas = l.produtos.values.where((p) => p['excluido'] != true && promoAtiva(p)).toList();
    final pad = EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 24);
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Promoções') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Promoções', style: titulo(28))])),
      Expanded(
        child: ListView(padding: pad, children: [
          Row(children: [
            Expanded(child: Text(ultimo == null ? 'Sem sugestões ainda.' : 'Sugestões de ${dataCurta(ultimo)}', style: titulo(17))),
            FilledButton.tonalIcon(
              key: const Key('atualizar-sugestoes'),
              onPressed: ocupado
                  ? null
                  : () async {
                      setState(() => ocupado = true);
                      try {
                        await l.relatorioAgora();
                        if (context.mounted) context.aviso('Sugestões atualizadas.');
                      } catch (e) {
                        if (context.mounted) context.aviso('$e', erro: true);
                      }
                      if (mounted) setState(() => ocupado = false);
                    },
              icon: const Icon(Icons.refresh),
              label: Text(ocupado ? 'Atualizando…' : 'Atualizar'),
            ),
          ]),
          const SizedBox(height: 8),
          for (final s in sugestoes) ...[_Sugestao(s), const SizedBox(height: 8)],
          if (sugestoes.isEmpty) const Vazio('Nenhuma sugestão nova. O servidor confere todo dia às 00:10: validade perto, produto parado e estoque alto.', icone: Icons.sell_outlined),
          const SizedBox(height: 12),
          Text('Em promoção agora', style: titulo(17)),
          const SizedBox(height: 6),
          for (final p in ativas)
            Cartao(
              key: Key('promo-ativa-${p['id']}'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Text('${emoji(p['nome'])} ', style: const TextStyle(fontSize: 22)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['nome'], style: titulo(15, peso: FontWeight.w600)),
                    Text('${brl(n0(p['preco']))} → ${brl(n0(p['preco_promocional']))}${p['promo_expira_em'] != null ? ' · até ${dataCurta(diaSP(p['promo_expira_em']))}' : ''}', style: const TextStyle(fontSize: 13)),
                  ]),
                ),
                TextButton(onPressed: () => l.enfileirar('promocao', {'produto_id': p['id'], 'preco': null}), child: const Text('Encerrar')),
              ]),
            ),
          if (ativas.isEmpty) const Text('Nenhuma.', style: TextStyle(color: Cores.sub)),
        ]),
      ),
    ]);
  }
}

class _Sugestao extends StatelessWidget {
  const _Sugestao(this.s);
  final Linha s;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final p = l.produtos[s['produto_id']]!;
    final motivos = List<Map>.from(s['motivos'] ?? const []);
    return Cartao(
      key: Key('sugestao-${s['produto_id']}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${emoji(p['nome'])} ', style: const TextStyle(fontSize: 22)),
          Expanded(child: Text(p['nome'], style: titulo(16))),
          for (final m in motivos) Padding(padding: const EdgeInsets.only(left: 4), child: Etiqueta(switch (m['tipo']) { 'validade' => 'validade', 'parado' => 'parado', 'estoque_alto' => 'estoque alto', _ => '${m['tipo']}' })),
        ]),
        const SizedBox(height: 4),
        Text('de ${brl(n(s['preco_atual']))} por ${brl(n(s['preco_sugerido']))} · margem ${pct(n(s['margem_resultante']))}', style: titulo(15, peso: FontWeight.w600)),
        for (final m in motivos) Text('• ${m['texto']}', style: const TextStyle(fontSize: 13, color: Cores.sub)),
        const SizedBox(height: 8),
        Row(children: [
          FilledButton(
            key: const Key('aplicar-sugestao'),
            onPressed: () => l.enfileirar('promocao', {'produto_id': p['id'], 'preco': s['preco_sugerido'], 'dias': 3, 'dia_sugestao': s['dia']}),
            child: const Text('Aplicar por 3 dias'),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const Key('ignorar-sugestao'),
            onPressed: () => l.enfileirar('responder_promocao', {'dia': s['dia'], 'produto_id': p['id'], 'status': 'ignorada'}),
            child: const Text('Ignorar'),
          ),
        ]),
      ]),
    );
  }
}
