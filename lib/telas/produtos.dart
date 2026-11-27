import 'package:material_ui/material_ui.dart';
import '../nucleo/calc.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/leitor.dart';
import '../ui/tema.dart';
import 'calculadora.dart';

class TelaProdutos extends StatefulWidget {
  const TelaProdutos({super.key});
  @override
  State<TelaProdutos> createState() => _TelaProdutosState();
}

class _TelaProdutosState extends State<TelaProdutos> {
  String termo = '';
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final lista = buscar(ativos(l.produtos), l.codigos, termo);
    final largo = MediaQuery.sizeOf(context).width >= 900;
    return Column(children: [
      if (!largo) Topo(titulo_: 'Produtos', sub: '${lista.length} produtos') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 8), child: Row(children: [Text('Produtos', style: titulo(28))])),
      Padding(
        padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 8),
        child: Row(children: [
          Expanded(child: TextField(key: const Key('busca-produtos'), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar por nome ou código'), onChanged: (v) => setState(() => termo = v))),
          const SizedBox(width: 8),
          FilledButton.icon(key: const Key('novo-produto'), onPressed: () => abrirProduto(context, null), icon: const Icon(Icons.add), label: const Text('Novo')),
        ]),
      ),
      Expanded(
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 0, largo ? 24 : 14, 20),
          itemCount: lista.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (c, i) {
            final p = lista[i];
            final cu = l.custos[p['id']];
            final cb = custoBase(p, cu);
            final m = margemDe(precoVenda(p), cb, l.modoMargem);
            final est = n(cu?['estoque']);
            final baixo = est != null && n(p['estoque_minimo']) != null && est <= n(p['estoque_minimo'])!;
            return Cartao(
              key: Key('produto-${p['id']}'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onTap: () => abrirProduto(context, p),
              child: Row(children: [
                Text(emoji(p['nome']), style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['nome'], style: titulo(16, peso: FontWeight.w600)),
                    Text(
                      [nomeUnidade(p['unidade']), if (est != null) 'estoque ${numero(est)}', if (l.admin && cb != null) 'custo ${brl(cb)}'].join(' · '),
                      style: TextStyle(fontSize: 12, color: baixo ? Cores.erro : Cores.sub),
                    ),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(brl(precoVenda(p)), style: titulo(17, peso: FontWeight.w700)),
                  if (promoAtiva(p)) const Etiqueta('promoção'),
                  if (n0(p['preco']) == 0) const Etiqueta('sem preço', cor: Cores.erro),
                  if (l.admin && m != null) Text('margem ${pct(m)}', style: const TextStyle(fontSize: 11, color: Cores.sub)),
                ]),
              ]),
            );
          },
        ),
      ),
    ]);
  }
}

Future<void> abrirProduto(BuildContext context, Linha? p) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SizedBox(height: MediaQuery.sizeOf(c).height * 0.88, child: FormProduto(produto: p)),
      ),
    );

/// Cadastro/edição de produto. Caixa cadastra produto novo (sem preço); preço, margem, promoção e fornecedor são do Admin.
class FormProduto extends StatefulWidget {
  const FormProduto({super.key, this.produto, this.aoSalvar, this.codigoInicial});
  final Linha? produto;
  final ValueChanged<String>? aoSalvar;
  final String? codigoInicial;
  @override
  State<FormProduto> createState() => _FormProdutoState();
}

class _FormProdutoState extends State<FormProduto> {
  late final nome = TextEditingController(text: widget.produto?['nome'] ?? '');
  late final categoria = TextEditingController(text: widget.produto?['categoria'] ?? '');
  late final preco = TextEditingController(text: widget.produto == null ? '' : numero(n0(widget.produto!['preco']), 2));
  late final minimo = TextEditingController(text: widget.produto?['estoque_minimo'] == null ? '' : numero(n(widget.produto!['estoque_minimo'])));
  late final validade = TextEditingController(text: widget.produto?['validade_dias']?.toString() ?? '');
  late final perda = TextEditingController(text: widget.produto == null ? '' : numero(n0(widget.produto!['perda_padrao'])));
  late String unidade = widget.produto?['unidade'] ?? 'kg';
  late String? fornecedor = widget.produto?['fornecedor_id'];
  late String base = widget.produto?['base_custo'] ?? 'medio';
  late double margem;
  late List<String> codigos;

  bool _ini = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ini) return;
    _ini = true;
    final l = context.lojaSemOuvir;
    margem = n(widget.produto?['margem_desejada']) ?? l.margemPadraoLoja;
    codigos = widget.produto == null ? [if (widget.codigoInicial != null) widget.codigoInicial!] : l.codigos.values.where((c) => c['produto_id'] == widget.produto!['id']).map((c) => c['codigo'] as String).toList();
  }

  void salvar([double? precoForcado]) {
    final l = context.lojaSemOuvir;
    if (nome.text.trim().isEmpty) return context.aviso('Dê um nome ao produto.', erro: true);
    final id = widget.produto?['id'] ?? novoId();
    final dados = <String, dynamic>{'id': id, 'nome': nome.text.trim(), 'unidade': unidade, 'categoria': categoria.text.trim().isEmpty ? null : categoria.text.trim(), 'codigos': codigos};
    if (l.admin) {
      dados.addAll({
        'preco': precoForcado ?? lerNumero(preco.text) ?? 0,
        'margem_desejada': margem,
        'fornecedor_id': fornecedor,
        'base_custo': base,
        'estoque_minimo': lerNumero(minimo.text),
        'validade_dias': int.tryParse(validade.text),
        'perda_padrao': lerNumero(perda.text) ?? 0,
      });
    } else if (widget.produto != null) {
      // Caixa só vincula códigos novos a um produto existente
      for (final c in codigos) {
        if (l.codigos[c] == null) l.enfileirar('codigo', {'codigo': c, 'produto_id': id});
      }
      Navigator.pop(context);
      return;
    }
    l.enfileirar('produto', dados);
    widget.aoSalvar?.call(id);
    Navigator.pop(context);
    context.aviso(l.admin ? 'Produto salvo.' : 'Produto cadastrado. O preço será definido pelo Admin.');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final p = widget.produto;
    final cu = p == null ? null : l.custos[p['id']];
    final cb = p == null ? null : custoBase({...p, 'base_custo': base}, cu);
    final podeEditar = l.admin || p == null;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
      Text(p == null ? 'Novo produto' : p['nome'], style: titulo(22)),
      if (!l.admin) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Preço, margem e promoção são definidos pelo Admin.', style: TextStyle(color: Cores.sub, fontSize: 13))),
      const SizedBox(height: 12),
      TextField(key: const Key('pf-nome'), controller: nome, enabled: podeEditar, decoration: const InputDecoration(labelText: 'Nome')),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: unidade,
            decoration: const InputDecoration(labelText: 'Unidade'),
            items: [for (final (v, nmm) in unidades) DropdownMenuItem(value: v, child: Text(nmm))],
            onChanged: podeEditar ? (v) => setState(() => unidade = v!) : null,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: categoria, enabled: podeEditar, decoration: const InputDecoration(labelText: 'Categoria'))),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        const Text('Códigos:', style: TextStyle(color: Cores.sub)),
        for (final c in codigos) InputChip(label: Text(c), onDeleted: l.admin ? () => setState(() => codigos.remove(c)) : null),
        ActionChip(
          key: const Key('pf-codigo'),
          avatar: const Icon(Icons.qr_code_scanner, size: 18),
          label: const Text('Adicionar código'),
          onPressed: () async {
            final c = await lerCodigo(context, tituloTela: 'Código do produto');
            if (c != null && !codigos.contains(c)) {
              final dono = l.codigos[c];
              if (dono != null && dono['produto_id'] != p?['id'] && !l.admin) {
                if (context.mounted) context.aviso('Esse código já é de outro produto.', erro: true);
                return;
              }
              setState(() => codigos.add(c));
            }
          },
        ),
      ]),
      if (l.admin) ...[
        const SizedBox(height: 12),
        CampoNumero(campoKey: const Key('pf-preco'), controller: preco, rotulo: 'Preço de venda (R\$/${nomeUnidade(unidade)})'),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String?>(
              initialValue: fornecedor,
              decoration: const InputDecoration(labelText: 'Fornecedor principal'),
              items: [
                const DropdownMenuItem(value: null, child: Text('—')),
                for (final f in l.fornecedores.values.where((f) => f['excluido'] != true)) DropdownMenuItem(value: f['id'] as String, child: Text(f['nome'])),
              ],
              onChanged: (v) => setState(() => fornecedor = v),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: base,
              decoration: const InputDecoration(labelText: 'Custo base'),
              items: const [DropdownMenuItem(value: 'medio', child: Text('Custo médio')), DropdownMenuItem(value: 'ultimo', child: Text('Último custo'))],
              onChanged: (v) => setState(() => base = v!),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: CampoNumero(controller: minimo, rotulo: 'Estoque mínimo')),
          const SizedBox(width: 8),
          Expanded(child: CampoNumero(controller: validade, rotulo: 'Validade (dias)')),
          const SizedBox(width: 8),
          Expanded(child: CampoNumero(controller: perda, rotulo: 'Perda %')),
        ]),
        const SizedBox(height: 12),
        Calculadora(
          custo: cb,
          precoAtual: lerNumero(preco.text) ?? 0,
          margem: margem,
          onMargem: (m) => setState(() => margem = m),
          unidade: nomeUnidade(unidade),
          onUsar: (v) => setState(() => preco.text = numero(v, 2)),
        ),
      ],
      if (p != null && cu != null) ...[
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Kpi('Estoque', numero(n0(cu['estoque'])), detalhe: nomeUnidade(p['unidade']))),
          const SizedBox(width: 8),
          Expanded(child: Kpi('Preço', brl(precoVenda(p)), detalhe: promoAtiva(p) ? 'promoção' : null)),
        ]),
      ],
      const SizedBox(height: 16),
      FilledButton(key: const Key('pf-salvar'), onPressed: () => salvar(), child: Text(podeEditar ? 'Salvar' : 'Salvar códigos')),
      if (l.admin && p != null) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () async {
            if (await confirmar(context, 'Apagar ${p['nome']}? As vendas antigas continuam.', sim: 'Apagar')) {
              l.enfileirar('produto', {'id': p['id'], 'excluido': true, 'ativo': false});
              if (context.mounted) Navigator.pop(context);
            }
          },
          child: const Text('Apagar produto'),
        ),
      ],
    ]);
  }
}
