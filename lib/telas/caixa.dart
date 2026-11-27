import 'package:material_ui/material_ui.dart';
import '../nucleo/config.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import 'conta_troco.dart';
import '../ui/leitor.dart';
import '../ui/tema.dart';

class ItemCarrinho {
  ItemCarrinho({required this.produtoId, required this.nome, required this.unidade, required this.quantidade, required this.precoUnit, double? total})
      : totalFixo = total;
  final String? produtoId;
  final String nome;
  final String? unidade;
  double quantidade;
  final double precoUnit;
  final double? totalFixo;
  double get total => totalFixo ?? r2(quantidade * precoUnit);
}

class TelaCaixa extends StatefulWidget {
  const TelaCaixa({super.key});
  @override
  State<TelaCaixa> createState() => _TelaCaixaState();
}

class _TelaCaixaState extends State<TelaCaixa> {
  final carrinho = <ItemCarrinho>[];
  String digitos = '';
  String forma = 'pix';
  final codCtrl = TextEditingController();
  final codFoco = FocusNode();

  double get valorDigitado => (int.tryParse(digitos) ?? 0) / 100;
  double get total => carrinho.isNotEmpty ? r2(carrinho.fold(0.0, (s, i) => s + i.total) + valorDigitado) : valorDigitado;

  void tecla(String t) => setState(() {
        if (t == 'C') {
          digitos = '';
        } else if (t == '<') {
          digitos = digitos.isEmpty ? '' : digitos.substring(0, digitos.length - 1);
        } else if (digitos.length < 8) {
          digitos = (digitos + t).replaceFirst(RegExp(r'^0+'), '');
        }
      });

  Future<void> adicionarProduto(Linha p, {double? quantidade, double? totalFixo}) async {
    var q = quantidade;
    if (q == null && p['unidade'] == 'kg' && totalFixo == null) {
      q = await pedirQuantidade(p);
      if (q == null) return;
    }
    setState(() {
      final pv = precoVenda(p);
      final ja = carrinho.where((i) => i.produtoId == p['id'] && i.unidade != 'kg' && i.totalFixo == null).firstOrNull;
      if (ja != null && totalFixo == null && q == null) {
        ja.quantidade += 1;
      } else {
        carrinho.add(ItemCarrinho(produtoId: p['id'], nome: p['nome'], unidade: p['unidade'], quantidade: q ?? 1, precoUnit: pv, total: totalFixo));
      }
    });
  }

  Future<double?> pedirQuantidade(Linha p) {
    final c = TextEditingController();
    return showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${emoji(p['nome'])} ${p['nome']}', style: titulo(20)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${brl(precoVenda(p))} por ${nomeUnidade(p['unidade'])}', style: const TextStyle(color: Cores.sub)),
          const SizedBox(height: 10),
          CampoNumero(campoKey: const Key('quantidade'), controller: c, rotulo: 'Peso / quantidade', sufixo: nomeUnidade(p['unidade']), autofocus: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(key: const Key('quantidade-ok'), onPressed: () => Navigator.pop(d, lerNumero(c.text)), child: const Text('Adicionar')),
        ],
      ),
    );
  }

  void codigoLido(String cod) {
    final l = context.lojaSemOuvir;
    final a = acharPorCodigo(cod, l.produtos, l.codigos);
    if (a == null) {
      context.aviso('Código $cod não cadastrado. Cadastre em Produtos.', erro: true);
      return;
    }
    adicionarProduto(a.produto, quantidade: a.quantidade, totalFixo: a.total);
  }

  Future<void> buscarProduto() async {
    final p = await escolherProduto(context);
    if (p != null) await adicionarProduto(p);
  }

  Future<void> registrar() async {
    final l = context.lojaSemOuvir;
    final t = total;
    if (t <= 0) return;
    double? recebido, troco;
    if (forma == 'dinheiro') {
      final c = TextEditingController();
      final r = await showDialog<double>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Total ${brl(t)}', style: titulo(22)),
          content: CampoNumero(campoKey: const Key('recebido'), controller: c, rotulo: 'Recebido (opcional)', autofocus: true),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, -1), child: const Text('Sem troco')),
            FilledButton(key: const Key('recebido-ok'), onPressed: () => Navigator.pop(d, lerNumero(c.text) ?? -1), child: const Text('OK')),
          ],
        ),
      );
      if (r == null) return;
      if (r >= t) {
        recebido = r;
        troco = r2(r - t);
      }
    }
    final id = novoId();
    final itens = [
      for (var i = 0; i < carrinho.length; i++)
        {
          'id': '$id-${i + 1}', 'produto_id': carrinho[i].produtoId, 'nome': carrinho[i].nome, 'unidade': carrinho[i].unidade,
          'quantidade': carrinho[i].quantidade, 'preco_unit': carrinho[i].precoUnit, 'total': carrinho[i].total,
        },
      if (carrinho.isNotEmpty && valorDigitado > 0)
        {'id': '$id-${carrinho.length + 1}', 'produto_id': null, 'nome': 'Avulso', 'unidade': null, 'quantidade': 1, 'preco_unit': valorDigitado, 'total': valorDigitado},
    ];
    l.enfileirar('venda', {'id': id, 'total': t, 'forma': forma, 'recebido': recebido, 'troco': troco, 'criado_em': agoraIso(), if (itens.isNotEmpty) 'itens': itens});
    setState(() {
      carrinho.clear();
      digitos = '';
    });
    if (mounted) context.aviso(troco != null && troco > 0 ? 'Venda registrada · troco ${brl(troco)}' : 'Venda registrada · ${brl(t)}');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final r = l.resumoDia();
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final visor = Container(
      key: const Key('visor'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(color: Cores.tinta, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(carrinho.isEmpty ? 'Venda rápida (só valor)' : 'Total da venda', style: const TextStyle(color: Colors.white60, fontSize: 13)),
        FittedBox(fit: BoxFit.scaleDown, child: Text(brl(total), key: const Key('total'), style: titulo(44, peso: FontWeight.w800, cor: Colors.white))),
        for (final (i, it) in carrinho.indexed)
          Dismissible(
            key: ObjectKey(it),
            onDismissed: (_) => setState(() => carrinho.removeAt(i)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text('${it.nome} · ${numero(it.quantidade)} ${nomeUnidade(it.unidade)}', style: const TextStyle(color: Colors.white, fontSize: 14))),
                Text(brl(it.total), style: const TextStyle(color: Colors.white, fontSize: 14)),
                IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 16, color: Colors.white54), onPressed: () => setState(() => carrinho.removeAt(i))),
              ]),
            ),
          ),
        if (carrinho.isNotEmpty && valorDigitado > 0) Text('+ avulso ${brl(valorDigitado)}', style: const TextStyle(color: Colors.white70)),
      ]),
    );
    final teclado = Column(children: [
      for (final linha in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['C', '0', '<']])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            for (final t in linha)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      key: Key('tecla-$t'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => tecla(t),
                      child: SizedBox(height: 54, child: Center(child: t == '<' ? const Icon(Icons.backspace_outlined) : Text(t, style: titulo(22, peso: FontWeight.w600)))),
                    ),
                  ),
                ),
              ),
          ]),
        ),
    ]);
    final acoes = Row(children: [
      Expanded(
        child: FilledButton.tonalIcon(
          key: const Key('ler-codigo'),
          onPressed: () async {
            final c = await lerCodigo(context);
            if (c != null) codigoLido(c);
          },
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Ler código'),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(child: FilledButton.tonalIcon(key: const Key('buscar-produto'), onPressed: buscarProduto, icon: const Icon(Icons.search), label: const Text('Produto'))),
    ]);
    final formas = SegmentedButton<String>(
      key: const Key('formas'),
      segments: const [
        ButtonSegment(value: 'dinheiro', label: Text('Dinheiro')),
        ButtonSegment(value: 'pix', label: Text('Pix')),
        ButtonSegment(value: 'cartao', label: Text('Cartão')),
      ],
      selected: {forma},
      onSelectionChanged: (s) => setState(() => forma = s.first),
      showSelectedIcon: false,
    );
    final botao = FilledButton(
      key: const Key('registrar'),
      style: FilledButton.styleFrom(backgroundColor: Cores.tangerina, minimumSize: const Size.fromHeight(60)),
      onPressed: total > 0 ? registrar : null,
      child: Text('Registrar venda · ${brl(total)}', style: titulo(18, cor: Colors.white)),
    );
    // leitor USB no computador: o campo recebe o código + Enter
    final campoLeitor = TextField(
      key: const Key('campo-leitor'),
      controller: codCtrl,
      focusNode: codFoco,
      decoration: const InputDecoration(prefixIcon: Icon(Icons.qr_code_2), hintText: 'Leitor de código (USB) ou digite e Enter'),
      onSubmitted: (v) {
        if (v.trim().isNotEmpty) codigoLido(v.trim());
        codCtrl.clear();
        codFoco.requestFocus();
      },
    );
    final resumo = Cartao(
      key: const Key('resumo-dia'),
      child: Row(children: [
        Expanded(child: Text.rich(TextSpan(children: [const TextSpan(text: 'Hoje: '), TextSpan(text: '${r.n} vendas · ${brl(r.total)}', style: const TextStyle(fontWeight: FontWeight.w700))]))),
        Text('lucro ${r.estimado ? '≈ ' : ''}${brl(r.lucro)}', key: const Key('lucro-dia'), style: titulo(15, cor: Cores.ok)),
      ]),
    );
    final lista = _VendasHoje();
    final sub = '${l.operador.isEmpty ? 'sem operador' : '👤 ${l.operador}'} · ${Config.nomeLoja}';
    if (largo) {
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          child: Row(children: [
            Text('Caixa', style: titulo(28)),
            const SizedBox(width: 12),
            TextButton.icon(key: const Key('operador'), onPressed: () => perguntarOperador(context), icon: const Icon(Icons.person_outline), label: Text(l.operador.isEmpty ? 'Quem está no caixa?' : l.operador)),
            const Spacer(),
            FilledButton.tonalIcon(
              key: const Key('abrir-calculadora'),
              onPressed: () => abrirCalculadora(context, totalVenda: total > 0 ? total : null),
              icon: const Icon(Icons.calculate_outlined),
              label: const Text('Calculadora e troco'),
            ),
          ]),
        ),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 5,
              child: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 12, 24), children: [campoLeitor, const SizedBox(height: 10), visor, const SizedBox(height: 10), acoes, const SizedBox(height: 10), resumo, const SizedBox(height: 10), lista]),
            ),
            SizedBox(
              width: 380,
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 24, 24), children: [teclado, const SizedBox(height: 4), formas, const SizedBox(height: 12), botao]),
            ),
          ]),
        ),
      ]);
    }
    return Column(children: [
      Topo(titulo_: 'Caixa', sub: sub, acoes: [
        IconButton(
          key: const Key('abrir-calculadora'),
          tooltip: 'Calculadora e troco',
          onPressed: () => abrirCalculadora(context, totalVenda: total > 0 ? total : null),
          icon: const Icon(Icons.calculate_outlined, color: Colors.white),
        ),
        IconButton(key: const Key('operador'), onPressed: () => perguntarOperador(context), icon: const Icon(Icons.person_outline, color: Colors.white)),
      ]),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 20), children: [
          visor,
          const SizedBox(height: 10),
          acoes,
          const SizedBox(height: 10),
          teclado,
          formas,
          const SizedBox(height: 10),
          botao,
          const SizedBox(height: 10),
          resumo,
          const SizedBox(height: 10),
          lista,
        ]),
      ),
    ]);
  }
}

class _VendasHoje extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final hoje = diaSP();
    final vs = l.vendas.values.where((v) => diaSP(v['criado_em']) == hoje).toList()..sort((a, b) => (b['criado_em'] as String).compareTo(a['criado_em']));
    if (vs.isEmpty) return const SizedBox.shrink();
    return Cartao(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Vendas de hoje', style: titulo(16)),
        for (final v in vs.take(30))
          ListTile(
            key: Key('venda-${v['id']}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${brl(n0(v['total']))} · ${rotuloForma(v['forma'])}',
                style: TextStyle(fontWeight: FontWeight.w600, decoration: v['excluido'] == true ? TextDecoration.lineThrough : null)),
            subtitle: Text([horaSP(v['criado_em']), if (v['operador'] != null) v['operador'], if (v['tem_itens'] == true) 'com itens', if (v['_pendente'] == true) 'na fila'].join(' · ')),
            trailing: v['excluido'] == true || (v['aparelho'] != l.uid && !l.admin)
                ? null
                : IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirmar(context, 'Excluir a venda de ${brl(n0(v['total']))}? O estoque volta.', sim: 'Excluir')) {
                        l.enfileirar('excluir_venda', {'id': v['id']});
                      }
                    },
                  ),
          ),
      ]),
    );
  }
}

/// Escolher um produto (busca por nome ou código).
Future<Linha?> escolherProduto(BuildContext context, {String tituloTela = 'Produto'}) => showModalBottomSheet<Linha>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SizedBox(height: MediaQuery.sizeOf(c).height * 0.8, child: _Escolher(tituloTela)),
    );

class _Escolher extends StatefulWidget {
  const _Escolher(this.tituloTela);
  final String tituloTela;
  @override
  State<_Escolher> createState() => _EscolherState();
}

class _EscolherState extends State<_Escolher> {
  String termo = '';
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final lista = buscar(ativos(l.produtos), l.codigos, termo);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(children: [
        TextField(
          key: const Key('busca-escolher'),
          autofocus: true,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Nome ou código'),
          onChanged: (v) => setState(() => termo = v),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(children: [
            for (final p in lista.take(80))
              ListTile(
                key: Key('escolher-${p['id']}'),
                leading: Text(emoji(p['nome']), style: const TextStyle(fontSize: 24)),
                title: Text(p['nome']),
                subtitle: Text('${brl(precoVenda(p))} / ${nomeUnidade(p['unidade'])}${promoAtiva(p) ? ' · promoção' : ''}'),
                onTap: () => Navigator.pop(context, p),
              ),
            if (lista.isEmpty) const Vazio('Nenhum produto encontrado.'),
          ]),
        ),
      ]),
    );
  }
}
