import 'package:material_ui/material_ui.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';

/// Fornecedores (só Admin). A lista começa vazia.
class TelaFornecedores extends StatelessWidget {
  const TelaFornecedores({super.key});
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final lista = l.fornecedores.values.where((f) => f['excluido'] != true).toList()..sort((a, b) => semAcento(a['nome']).compareTo(semAcento(b['nome'])));
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Fornecedores') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Fornecedores', style: titulo(28))])),
      Padding(
        padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 6),
        child: Row(children: [
          Expanded(child: Text('${lista.length} fornecedor(es)', style: const TextStyle(color: Cores.sub))),
          FilledButton.icon(key: const Key('novo-fornecedor'), onPressed: () => _editar(context, null), icon: const Icon(Icons.add), label: const Text('Novo')),
        ]),
      ),
      Expanded(
        child: lista.isEmpty
            ? const Vazio('Nenhum fornecedor ainda. Cadastre para comparar preços.', icone: Icons.local_shipping_outlined)
            : ListView.separated(
                padding: EdgeInsets.fromLTRB(largo ? 24 : 14, 4, largo ? 24 : 14, 20),
                itemCount: lista.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (c, i) {
                  final f = lista[i];
                  final compras = l.precosDiarios.values.where((x) => x['fornecedor_id'] == f['id']).length;
                  return Cartao(
                    key: Key('fornecedor-${f['id']}'),
                    onTap: () => _editar(context, f),
                    child: Row(children: [
                      const Icon(Icons.local_shipping_outlined, color: Cores.berinjela),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(f['nome'], style: titulo(16, peso: FontWeight.w600)),
                          Text([if (f['tipo'] != null) f['tipo'], if (f['telefone'] != null) f['telefone'], '$compras registro(s) de preço'].join(' · '), style: const TextStyle(fontSize: 12, color: Cores.sub)),
                        ]),
                      ),
                      if (f['ativo'] == false) const Etiqueta('inativo', cor: Cores.sub),
                    ]),
                  );
                },
              ),
      ),
    ]);
  }

  Future<void> _editar(BuildContext context, Linha? f) async {
    final l = context.lojaSemOuvir;
    final nome = TextEditingController(text: f?['nome'] ?? '');
    final tipo = TextEditingController(text: f?['tipo'] ?? '');
    final tel = TextEditingController(text: f?['telefone'] ?? '');
    final obs = TextEditingController(text: f?['observacoes'] ?? '');
    var ativo = f?['ativo'] != false;
    await showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, st) => AlertDialog(
          title: Text(f == null ? 'Novo fornecedor' : 'Fornecedor', style: titulo(20)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(key: const Key('forn-nome'), controller: nome, autofocus: true, decoration: const InputDecoration(labelText: 'Nome')),
              const SizedBox(height: 8),
              TextField(controller: tipo, decoration: const InputDecoration(labelText: 'Tipo (Ceasa, sítio, distribuidor…)')),
              const SizedBox(height: 8),
              TextField(controller: tel, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefone')),
              const SizedBox(height: 8),
              TextField(controller: obs, decoration: const InputDecoration(labelText: 'Observações')),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Ativo'), value: ativo, onChanged: (v) => st(() => ativo = v)),
            ]),
          ),
          actions: [
            if (f != null)
              TextButton(onPressed: () {
                l.enfileirar('fornecedor', {'id': f['id'], 'nome': f['nome'], 'excluido': true, 'ativo': false});
                Navigator.pop(d);
              }, child: const Text('Apagar', style: TextStyle(color: Cores.erro))),
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
            FilledButton(
              key: const Key('forn-salvar'),
              onPressed: () {
                if (nome.text.trim().isEmpty) return;
                l.enfileirar('fornecedor', {
                  'id': f?['id'] ?? novoId(), 'nome': nome.text.trim(), 'tipo': tipo.text.trim().isEmpty ? null : tipo.text.trim(),
                  'telefone': tel.text.trim().isEmpty ? null : tel.text.trim(), 'observacoes': obs.text.trim().isEmpty ? null : obs.text.trim(), 'ativo': ativo, 'excluido': false,
                });
                Navigator.pop(d);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }
}
