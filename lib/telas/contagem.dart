import 'package:material_ui/material_ui.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';

/// Contagem inicial (rápida) de estoque: digita o que tem de cada produto e, se souber, o custo. Só Admin.
class TelaContagem extends StatefulWidget {
  const TelaContagem({super.key});
  @override
  State<TelaContagem> createState() => _TelaContagemState();
}

class _TelaContagemState extends State<TelaContagem> {
  final qtd = <String, TextEditingController>{};
  final custo = <String, TextEditingController>{};
  String termo = '';

  TextEditingController _c(Map<String, TextEditingController> m, String id) => m.putIfAbsent(id, TextEditingController.new);

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final lista = buscar(ativos(l.produtos), l.codigos, termo);
    final preenchidos = qtd.entries.where((e) => lerNumero(e.value.text) != null).length;
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Contagem de estoque', sub: 'Digite o que tem agora de cada produto') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Contagem de estoque', style: titulo(28))])),
      Padding(
        padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 6),
        child: TextField(key: const Key('busca-contagem'), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Filtrar produtos'), onChanged: (v) => setState(() => termo = v)),
      ),
      Expanded(
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 4, largo ? 24 : 14, 12),
          itemCount: lista.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (c, i) {
            final p = lista[i];
            final cu = l.custos[p['id']];
            return Cartao(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                Text('${emoji(p['nome'])} ', style: const TextStyle(fontSize: 22)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['nome'], style: titulo(15, peso: FontWeight.w600)),
                    Text('agora ${numero(n0(cu?['estoque']))} ${nomeUnidade(p['unidade'])}', style: const TextStyle(fontSize: 12, color: Cores.sub)),
                  ]),
                ),
                SizedBox(width: 96, child: CampoNumero(campoKey: Key('contagem-qtd-${p['id']}'), controller: _c(qtd, p['id']), rotulo: 'Tem', onChanged: (_) => setState(() {}))),
                const SizedBox(width: 6),
                SizedBox(width: 96, child: CampoNumero(controller: _c(custo, p['id']), rotulo: 'Custo R\$')),
              ]),
            );
          },
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 0, largo ? 24 : 14, 14),
        child: FilledButton(
          key: const Key('contagem-salvar'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: preenchidos == 0
              ? null
              : () {
                  final itens = [
                    for (final e in qtd.entries)
                      if (lerNumero(e.value.text) != null) {'produto_id': e.key, 'quantidade': lerNumero(e.value.text), 'custo': lerNumero(custo[e.key]?.text)},
                  ];
                  l.enfileirar('contagem', {'id': novoId(), 'itens': itens});
                  setState(() {
                    qtd.clear();
                    custo.clear();
                  });
                  context.aviso('Contagem de ${itens.length} produto(s) salva.');
                },
          child: Text('Salvar contagem ($preenchidos)'),
        ),
      ),
    ]);
  }
}
