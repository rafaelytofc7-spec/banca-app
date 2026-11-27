import 'package:material_ui/material_ui.dart';
import '../nucleo/produtos.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';
import 'caixa.dart' show escolherProduto;

const _status = {'pendente': 'Pendente', 'separando': 'Separando', 'pronta': 'Pronta', 'entregue': 'Entregue', 'cancelada': 'Cancelada'};
const _proximo = {'pendente': 'separando', 'separando': 'pronta'};

class TelaEncomendas extends StatefulWidget {
  const TelaEncomendas({super.key});
  @override
  State<TelaEncomendas> createState() => _TelaEncomendasState();
}

class _TelaEncomendasState extends State<TelaEncomendas> {
  bool verConcluidas = false;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final hoje = diaSP();
    final todas = l.encomendas.values.where((e) => e['excluido'] != true).toList()
      ..sort((a, b) => ((a['data_entrega'] as String?) ?? '9999').compareTo((b['data_entrega'] as String?) ?? '9999'));
    final abertas = todas.where((e) => !const ['entregue', 'cancelada'].contains(e['status'])).toList();
    final lista = verConcluidas ? todas.where((e) => const ['entregue', 'cancelada'].contains(e['status'])).toList().reversed.toList() : abertas;
    final atrasadas = abertas.where((e) => e['data_entrega'] != null && (e['data_entrega'] as String).substring(0, 10).compareTo(hoje) < 0).length;
    return Column(children: [
      if (!largo) Topo(titulo_: 'Encomendas', sub: '${abertas.length} abertas${atrasadas > 0 ? ' · $atrasadas atrasada(s)' : ''}') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Encomendas', style: titulo(28))])),
      Padding(
        padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 6),
        child: Row(children: [
          ChoiceChip(label: Text('Abertas (${abertas.length})'), selected: !verConcluidas, onSelected: (_) => setState(() => verConcluidas = false)),
          const SizedBox(width: 6),
          ChoiceChip(label: const Text('Concluídas'), selected: verConcluidas, onSelected: (_) => setState(() => verConcluidas = true)),
          const Spacer(),
          FilledButton.icon(key: const Key('nova-encomenda'), onPressed: () => abrirEncomenda(context, null), icon: const Icon(Icons.add), label: const Text('Nova')),
        ]),
      ),
      Expanded(
        child: lista.isEmpty
            ? const Vazio('Nenhuma encomenda aqui.', icone: Icons.assignment_outlined)
            : ListView.separated(
                padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 4, largo ? 24 : 14, 20),
                itemCount: lista.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (c, i) => _CartaoEncomenda(lista[i]),
              ),
      ),
    ]);
  }
}

class _CartaoEncomenda extends StatelessWidget {
  const _CartaoEncomenda(this.e);
  final Linha e;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final hoje = diaSP();
    final data = (e['data_entrega'] as String?)?.substring(0, 10);
    final atrasada = data != null && data.compareTo(hoje) < 0 && !const ['entregue', 'cancelada'].contains(e['status']);
    final its = l.encItens.values.where((i) => i['encomenda_id'] == e['id']).toList();
    final falta = n0(e['valor']) - n0(e['sinal']);
    return Cartao(
      key: Key('encomenda-${e['id']}'),
      onTap: () => abrirEncomenda(context, e),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(e['cliente'] ?? 'Sem nome', style: titulo(17))),
          Etiqueta(_status[e['status']] ?? e['status'], cor: e['status'] == 'pronta' ? Cores.ok : e['status'] == 'cancelada' ? Cores.sub : Cores.berinjela),
        ]),
        if ((e['descricao'] ?? '').toString().isNotEmpty) Text(e['descricao'], style: const TextStyle(fontSize: 14)),
        if (its.isNotEmpty) Text(its.map((i) => '${i['nome']} ${numero(n0(i['quantidade']))}').join(', '), style: const TextStyle(fontSize: 13, color: Cores.sub)),
        const SizedBox(height: 4),
        Text(
          [if (data != null) 'entrega ${dataCurta(data)}', 'valor ${brl(n0(e['valor']))}', if (n0(e['sinal']) > 0) 'sinal ${brl(n0(e['sinal']))}', if (e['_pendente'] == true) 'na fila'].join(' · '),
          style: TextStyle(fontSize: 13, color: atrasada ? Cores.erro : Cores.sub, fontWeight: atrasada ? FontWeight.w700 : null),
        ),
        if (!const ['entregue', 'cancelada'].contains(e['status']))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              if (_proximo[e['status']] != null)
                OutlinedButton(
                  key: const Key('avancar-encomenda'),
                  onPressed: () => l.enfileirar('encomenda', {'id': e['id'], 'status': _proximo[e['status']]}),
                  child: Text('→ ${_status[_proximo[e['status']]]}'),
                ),
              const Spacer(),
              FilledButton(
                key: const Key('entregar-encomenda'),
                onPressed: () async {
                  final forma = await _escolherForma(context, 'Entregar e receber ${brl(falta > 0 ? falta : 0)}?');
                  if (forma == null) return;
                  if (falta > 0) {
                    l.enfileirar('venda', {'id': novoId(), 'total': r2(falta), 'forma': forma, 'criado_em': agoraIso()});
                  }
                  l.enfileirar('encomenda', {'id': e['id'], 'status': 'entregue', 'pago': true, 'forma_pagamento': forma});
                  if (context.mounted) context.aviso('Encomenda entregue${falta > 0 ? ' · venda de ${brl(falta)} registrada' : ''}.');
                },
                child: const Text('Entregar'),
              ),
            ]),
          ),
      ]),
    );
  }
}

Future<String?> _escolherForma(BuildContext context, String pergunta) => showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(title: Text(pergunta, style: titulo(18)), children: [
        for (final (f, nome) in const [('dinheiro', 'Dinheiro'), ('pix', 'Pix'), ('cartao', 'Cartão')])
          SimpleDialogOption(key: Key('forma-$f'), onPressed: () => Navigator.pop(d, f), child: Padding(padding: const EdgeInsets.all(6), child: Text(nome, style: titulo(16, peso: FontWeight.w600)))),
      ]),
    );

Future<void> abrirEncomenda(BuildContext context, Linha? e) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SizedBox(height: MediaQuery.sizeOf(c).height * 0.88, child: _FormEncomenda(e)),
      ),
    );

class _FormEncomenda extends StatefulWidget {
  const _FormEncomenda(this.e);
  final Linha? e;
  @override
  State<_FormEncomenda> createState() => _FormEncomendaState();
}

class _FormEncomendaState extends State<_FormEncomenda> {
  late final cliente = TextEditingController(text: widget.e?['cliente'] ?? '');
  late final telefone = TextEditingController(text: widget.e?['telefone'] ?? '');
  late final descricao = TextEditingController(text: widget.e?['descricao'] ?? '');
  late final valor = TextEditingController(text: widget.e == null ? '' : numero(n0(widget.e!['valor']), 2));
  late final sinal = TextEditingController();
  late DateTime? entrega = widget.e?['data_entrega'] == null ? DateTime.now().add(const Duration(days: 1)) : DateTime.tryParse(widget.e!['data_entrega']);
  final itens = <Map<String, dynamic>>[];
  String formaSinal = 'pix';

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final e = widget.e;
    if (e != null && itens.isEmpty) {
      itens.addAll(l.encItens.values.where((i) => i['encomenda_id'] == e['id']).map((i) => {...i}));
    }
    final totalItens = itens.fold<double>(0, (s, i) => s + n0(i['quantidade']) * n0(i['preco_unit']));
    return ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
      Text(e == null ? 'Nova encomenda' : 'Encomenda', style: titulo(22)),
      const SizedBox(height: 12),
      TextField(key: const Key('ef-cliente'), controller: cliente, decoration: const InputDecoration(labelText: 'Cliente')),
      const SizedBox(height: 10),
      TextField(controller: telefone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefone')),
      const SizedBox(height: 10),
      TextField(key: const Key('ef-descricao'), controller: descricao, maxLines: 2, decoration: const InputDecoration(labelText: 'O que é (ex.: cesta de frutas)')),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () async {
          final d = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 120)), initialDate: entrega ?? DateTime.now());
          if (d != null) setState(() => entrega = d);
        },
        icon: const Icon(Icons.event),
        label: Text(entrega == null ? 'Data de entrega' : 'Entrega ${dataCurta(entrega!.toIso8601String().substring(0, 10))}'),
      ),
      const SizedBox(height: 10),
      for (final (i, it) in itens.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${it['nome']} · ${numero(n0(it['quantidade']))}'),
          subtitle: Text(brl(n0(it['quantidade']) * n0(it['preco_unit']))),
          trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => itens.removeAt(i))),
        ),
      TextButton.icon(
        key: const Key('ef-produto'),
        onPressed: () async {
          final p = await escolherProduto(context);
          if (p == null || !context.mounted) return;
          final q = TextEditingController(text: '1');
          final qtd = await showDialog<double>(
            context: context,
            builder: (d) => AlertDialog(
              title: Text(p['nome']),
              content: CampoNumero(campoKey: const Key('ef-qtd'), controller: q, rotulo: 'Quantidade', sufixo: nomeUnidade(p['unidade']), autofocus: true),
              actions: [FilledButton(key: const Key('ef-qtd-ok'), onPressed: () => Navigator.pop(d, lerNumero(q.text)), child: const Text('OK'))],
            ),
          );
          if (qtd != null && qtd > 0) {
            setState(() {
              itens.add({'produto_id': p['id'], 'nome': p['nome'], 'quantidade': qtd, 'preco_unit': precoVenda(p)});
              if ((lerNumero(valor.text) ?? 0) == 0 || valor.text == numero(totalItens, 2)) valor.text = numero(totalItens + qtd * precoVenda(p), 2);
            });
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Adicionar produto'),
      ),
      Row(children: [
        Expanded(child: CampoNumero(campoKey: const Key('ef-valor'), controller: valor, rotulo: 'Valor total (R\$)')),
        const SizedBox(width: 8),
        if (e == null) Expanded(child: CampoNumero(campoKey: const Key('ef-sinal'), controller: sinal, rotulo: 'Sinal pago agora (R\$)', onChanged: (_) => setState(() {}))),
      ]),
      if (e == null && (lerNumero(sinal.text) ?? 0) > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'dinheiro', label: Text('Dinheiro')), ButtonSegment(value: 'pix', label: Text('Pix')), ButtonSegment(value: 'cartao', label: Text('Cartão'))],
            selected: {formaSinal},
            onSelectionChanged: (s) => setState(() => formaSinal = s.first),
            showSelectedIcon: false,
          ),
        ),
      const SizedBox(height: 16),
      FilledButton(
        key: const Key('ef-salvar'),
        onPressed: () {
          final id = e?['id'] ?? novoId();
          final s = e == null ? (lerNumero(sinal.text) ?? 0) : n0(e['sinal']);
          final dados = <String, dynamic>{
            'id': id, 'cliente': cliente.text.trim(), 'telefone': telefone.text.trim().isEmpty ? null : telefone.text.trim(),
            'descricao': descricao.text.trim(), 'data_entrega': entrega?.toIso8601String().substring(0, 10), 'valor': lerNumero(valor.text) ?? totalItens,
            'sinal': s, 'itens': [for (final it in itens) {'produto_id': it['produto_id'], 'nome': it['nome'], 'quantidade': it['quantidade'], 'preco_unit': it['preco_unit']}],
            if (e == null) 'criado_em': agoraIso(),
          };
          l.enfileirar('encomenda', dados);
          // o sinal entra no caixa como venda só com valor
          if (e == null && s > 0) l.enfileirar('venda', {'id': novoId(), 'total': r2(s), 'forma': formaSinal, 'criado_em': agoraIso()});
          Navigator.pop(context);
          context.aviso(s > 0 && e == null ? 'Encomenda salva · sinal de ${brl(s)} registrado no caixa.' : 'Encomenda salva.');
        },
        child: const Text('Salvar encomenda'),
      ),
      if (e != null && !const ['entregue', 'cancelada'].contains(e['status'])) ...[
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () {
          l.enfileirar('encomenda', {'id': e['id'], 'status': 'cancelada'});
          Navigator.pop(context);
        }, child: const Text('Cancelar encomenda')),
      ],
    ]);
  }
}
