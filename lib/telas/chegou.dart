import 'package:material_ui/material_ui.dart';
import '../nucleo/calc.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/leitor.dart';
import '../ui/tema.dart';
import 'caixa.dart' show escolherProduto;
import 'calculadora.dart';
import 'produtos.dart' show FormProduto;

class _Linha {
  _Linha(this.produto);
  Linha produto;
  final qtd = TextEditingController();
  final valor = TextEditingController();
  final perda = TextEditingController();
  DateTime? validade;
  double? margem;
  bool usarPreco = false;
}

/// Chegada de mercadoria: Caixa e Admin registram; só o Admin muda preço.
class TelaChegou extends StatefulWidget {
  const TelaChegou({super.key});
  @override
  State<TelaChegou> createState() => _TelaChegouState();
}

class _TelaChegouState extends State<TelaChegou> {
  final linhas = <_Linha>[];
  String? fornecedor;
  final frete = TextEditingController();
  final obs = TextEditingController();

  Future<void> adicionar([Linha? p]) async {
    final escolhido = p ?? await escolherProduto(context, tituloTela: 'O que chegou?');
    if (escolhido == null) return;
    final ln = _Linha(escolhido);
    final pp = n(escolhido['perda_padrao']);
    if (pp != null && pp > 0) ln.perda.text = numero(pp);
    if (escolhido['fornecedor_id'] != null) fornecedor ??= escolhido['fornecedor_id'];
    setState(() => linhas.add(ln));
  }

  Future<void> porCodigo() async {
    final l = context.lojaSemOuvir;
    final c = await lerCodigo(context, tituloTela: 'Código do produto');
    if (c == null || !mounted) return;
    final a = acharPorCodigo(c, l.produtos, l.codigos);
    if (a != null) return adicionar(a.produto);
    if (!await confirmar(context, 'Código $c não cadastrado. Cadastrar produto novo?', sim: 'Cadastrar')) return;
    if (!mounted) return;
    String? novo;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => SizedBox(height: MediaQuery.sizeOf(s).height * 0.8, child: _NovoComCodigo(codigo: c, aoSalvar: (id) => novo = id)),
    );
    if (novo != null && l.produtos[novo] != null) await adicionar(l.produtos[novo]);
  }

  void salvar() {
    final l = context.lojaSemOuvir;
    final validas = linhas.where((x) => (lerNumero(x.qtd.text) ?? 0) > 0).toList();
    if (validas.isEmpty) return context.aviso('Informe a quantidade.', erro: true);
    final id = novoId();
    l.enfileirar('entrada', {
      'id': id,
      'fornecedor_id': fornecedor,
      'data': agoraIso(),
      'frete': lerNumero(frete.text) ?? 0,
      'observacao': obs.text.trim().isEmpty ? null : obs.text.trim(),
      'itens': [
        for (final (i, x) in validas.indexed)
          {
            'id': '$id-${i + 1}', 'produto_id': x.produto['id'], 'quantidade': lerNumero(x.qtd.text), 'valor_pago': lerNumero(x.valor.text) ?? 0,
            'perda_pct': lerNumero(x.perda.text) ?? 0, 'validade_em': x.validade?.toIso8601String().substring(0, 10),
          },
      ],
    });
    if (l.admin) {
      for (final x in validas) {
        if (!x.usarPreco) continue;
        final cef = _custo(x);
        final sug = precoSugerido(cef, x.margem ?? n(x.produto['margem_desejada']) ?? l.margemPadraoLoja, l.arredondamento, l.modoMargem);
        if (sug != null) l.enfileirar('preco', {'produto_id': x.produto['id'], 'preco': sug, 'margem': x.margem});
      }
    }
    setState(() {
      linhas.clear();
      frete.clear();
      obs.clear();
    });
    context.aviso('Entrada salva.');
  }

  double? _custo(_Linha x) {
    final totalValor = linhas.fold<double>(0, (s, y) => s + (lerNumero(y.valor.text) ?? 0));
    final v = lerNumero(x.valor.text) ?? 0;
    final fr = lerNumero(frete.text) ?? 0;
    return custoEfetivo(v, lerNumero(x.qtd.text) ?? 0, lerNumero(x.perda.text) ?? 0, totalValor > 0 ? fr * v / totalValor : 0);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final forn = l.fornecedores.values.where((f) => f['excluido'] != true && f['ativo'] != false).toList()..sort((a, b) => semAcento(a['nome']).compareTo(semAcento(b['nome'])));
    final pad = EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 24);
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Chegou mercadoria', sub: 'Caixa registra · preço só o Admin define') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Chegou mercadoria', style: titulo(28))])),
      Expanded(
        child: ListView(padding: pad, children: [
          DropdownButtonFormField<String?>(
            key: const Key('entrada-fornecedor'),
            initialValue: fornecedor,
            decoration: const InputDecoration(labelText: 'Fornecedor'),
            items: [const DropdownMenuItem(value: null, child: Text('— sem fornecedor —')), for (final f in forn) DropdownMenuItem(value: f['id'] as String, child: Text(f['nome']))],
            onChanged: (v) => setState(() => fornecedor = v),
          ),
          const SizedBox(height: 10),
          for (final (i, x) in linhas.indexed) ...[_cartaoLinha(context, x, i), const SizedBox(height: 10)],
          Row(children: [
            Expanded(child: FilledButton.tonalIcon(key: const Key('chegou-produto'), onPressed: () => adicionar(), icon: const Icon(Icons.add), label: const Text('Produto'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.tonalIcon(key: const Key('chegou-codigo'), onPressed: porCodigo, icon: const Icon(Icons.qr_code_scanner), label: const Text('Ler código'))),
          ]),
          if (linhas.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: CampoNumero(controller: frete, rotulo: 'Frete (R\$)', onChanged: (_) => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: obs, decoration: const InputDecoration(labelText: 'Observação'))),
            ]),
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('chegou-salvar'),
              style: FilledButton.styleFrom(backgroundColor: Cores.tangerina, minimumSize: const Size.fromHeight(56)),
              onPressed: salvar,
              child: const Text('Salvar entrada'),
            ),
          ],
          if (linhas.isEmpty) const Vazio('Adicione o que chegou: produto, quantidade e quanto pagou.', icone: Icons.inventory_2_outlined),
          const SizedBox(height: 16),
          _UltimasEntradas(),
        ]),
      ),
    ]);
  }

  Widget _cartaoLinha(BuildContext context, _Linha x, int i) {
    final l = context.loja;
    final p = x.produto;
    final cu = l.custos[p['id']];
    final cef = _custo(x);
    final qtd = lerNumero(x.qtd.text) ?? 0;
    final util = qtd * (1 - (lerNumero(x.perda.text) ?? 0) / 100);
    final medio = custoMedioNovo(n0(cu?['estoque']), n(cu?['custo_medio']), util, cef);
    final margem = x.margem ?? n(p['margem_desejada']) ?? l.margemPadraoLoja;
    return Cartao(
      key: Key('linha-entrada-$i'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${emoji(p['nome'])} ', style: const TextStyle(fontSize: 22)),
          Expanded(child: Text(p['nome'], style: titulo(17))),
          IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => linhas.removeAt(i))),
        ]),
        Text('estoque ${numero(n0(cu?['estoque']))} ${nomeUnidade(p['unidade'])}', style: const TextStyle(color: Cores.sub, fontSize: 13)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: CampoNumero(campoKey: Key('chegou-qtd-$i'), controller: x.qtd, rotulo: 'Quantidade', sufixo: nomeUnidade(p['unidade']), onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          Expanded(child: CampoNumero(campoKey: Key('chegou-valor-$i'), controller: x.valor, rotulo: 'Valor pago (R\$)', onChanged: (_) => setState(() {}))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: CampoNumero(controller: x.perda, rotulo: 'Perda estimada', sufixo: '%', onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)), initialDate: DateTime.now().add(const Duration(days: 3)));
                if (d != null) setState(() => x.validade = d);
              },
              icon: const Icon(Icons.event),
              label: Text(x.validade == null ? 'Validade' : dataCurta(x.validade!.toIso8601String().substring(0, 10))),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Text('Custo efetivo ${brl(cef)}/${nomeUnidade(p['unidade'])} · novo custo médio ${brl(medio)}', key: Key('chegou-custo-$i'), style: const TextStyle(fontSize: 13)),
        if (l.admin) ...[
          const SizedBox(height: 10),
          Calculadora(custo: p['base_custo'] == 'ultimo' ? cef : medio, precoAtual: n0(p['preco']), margem: margem, onMargem: (m) => setState(() => x.margem = m), unidade: nomeUnidade(p['unidade'])),
          SwitchListTile(
            key: Key('chegou-usar-preco-$i'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Usar o preço sugerido ao salvar'),
            value: x.usarPreco,
            onChanged: (v) => setState(() => x.usarPreco = v),
          ),
        ],
      ]),
    );
  }
}

class _NovoComCodigo extends StatelessWidget {
  const _NovoComCodigo({required this.codigo, required this.aoSalvar});
  final String codigo;
  final ValueChanged<String> aoSalvar;
  @override
  Widget build(BuildContext context) => _FormComCodigo(codigo: codigo, aoSalvar: aoSalvar);
}

class _FormComCodigo extends StatefulWidget {
  const _FormComCodigo({required this.codigo, required this.aoSalvar});
  final String codigo;
  final ValueChanged<String> aoSalvar;
  @override
  State<_FormComCodigo> createState() => _FormComCodigoState();
}

class _FormComCodigoState extends State<_FormComCodigo> {
  @override
  Widget build(BuildContext context) => FormProduto(produto: null, aoSalvar: widget.aoSalvar, codigoInicial: widget.codigo);
}

class _UltimasEntradas extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final es = l.entradas.values.toList()..sort((a, b) => (b['data'] as String).compareTo(a['data']));
    if (es.isEmpty) return const SizedBox.shrink();
    return Cartao(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Últimas entradas', style: titulo(16)),
        for (final e in es.take(10))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l.entradaItens.values.where((i) => i['entrada_id'] == e['id']).map((i) => '${l.produtos[i['produto_id']]?['nome'] ?? '?'} ${numero(n0(i['quantidade']))}').join(', ')),
            subtitle: Text('${dataCurta(diaSP(e['data']))} ${horaSP(e['data'])} · ${l.fornecedores[e['fornecedor_id']]?['nome'] ?? 'sem fornecedor'}${e['_pendente'] == true ? ' · na fila' : ''}'),
            trailing: Text(brl(n0(e['total']))),
          ),
      ]),
    );
  }
}
