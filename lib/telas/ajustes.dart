import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../nucleo/config.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';

class TelaAjustes extends StatelessWidget {
  const TelaAjustes({super.key});
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final erros = l.fila.where((o) => o['erro'] != null).toList();
    final pad = EdgeInsets.fromLTRB(largo ? 24 : 14, 12, largo ? 24 : 14, 30);
    return Column(children: [
      if (!largo) const Topo(titulo_: 'Ajustes') else Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Row(children: [Text('Ajustes', style: titulo(28))])),
      Expanded(
        child: ListView(padding: pad, children: [
          Cartao(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Este aparelho', style: titulo(17)),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.smartphone),
                title: Text(l.meuNome.isEmpty ? 'Sem nome' : l.meuNome),
                subtitle: Text('${l.admin ? 'Admin' : 'Caixa'} · ${Config.nomeLoja}'),
                trailing: TextButton(key: const Key('renomear-aparelho'), onPressed: () => _renomear(context, null, l.meuNome), child: const Text('Renomear')),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.badge_outlined),
                title: Text(l.operador.isEmpty ? 'Quem está no caixa? (opcional)' : 'No caixa: ${l.operador}'),
                trailing: TextButton(key: const Key('trocar-operador'), onPressed: () => perguntarOperador(context), child: const Text('Trocar')),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          _CartaoSync(erros: erros),
          const SizedBox(height: 10),
          if (l.admin) ...[
            const _Convites(),
            const SizedBox(height: 10),
            const _Aparelhos(),
            const SizedBox(height: 10),
            const _Margem(),
            const SizedBox(height: 10),
          ] else
            Cartao(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Virar Admin', style: titulo(17)),
                const Text('Leia o QR de convite de Admin ou digite o código de recuperação.', style: TextStyle(color: Cores.sub)),
                const SizedBox(height: 8),
                FilledButton.tonal(key: const Key('usar-codigo'), onPressed: () => _usarCodigo(context), child: const Text('Usar código')),
              ]),
            ),
          const SizedBox(height: 10),
          Text('Banca ${Config.versaoNome} (${Config.versaoCode}) · ${Config.plataforma} · loja ${l.loja}', style: const TextStyle(color: Cores.sub, fontSize: 12), textAlign: TextAlign.center),
        ]),
      ),
    ]);
  }

  static Future<void> _renomear(BuildContext context, String? outro, String atual) async {
    final l = context.lojaSemOuvir;
    final c = TextEditingController(text: atual);
    final nome = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nome do aparelho'),
        content: TextField(key: const Key('nome-aparelho'), controller: c, autofocus: true, maxLength: 40),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(key: const Key('salvar-nome-aparelho'), onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Salvar')),
        ],
      ),
    );
    if (nome == null || nome.isEmpty) return;
    try {
      await l.renomearAparelho(nome, outro);
      if (context.mounted) context.aviso('Nome salvo.');
    } catch (e) {
      if (context.mounted) context.aviso(Loja_msg(e), erro: true);
    }
  }

  static Future<void> _usarCodigo(BuildContext context) async {
    final l = context.lojaSemOuvir;
    final c = TextEditingController();
    final cod = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Código'),
        content: TextField(key: const Key('codigo-admin'), controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Convite ou código de recuperação')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(key: const Key('codigo-admin-ok'), onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Entrar')),
        ],
      ),
    );
    if (cod == null || cod.isEmpty) return;
    final erro = await l.usarCodigo(cod);
    if (context.mounted) context.aviso(erro ?? (l.admin ? 'Agora este aparelho é Admin.' : 'Código aceito.'), erro: erro != null);
  }
}

// ignore: non_constant_identifier_names
String Loja_msg(Object e) => '$e'.replaceFirst('Exception: ', '');

class _CartaoSync extends StatelessWidget {
  const _CartaoSync({required this.erros});
  final List<Linha> erros;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final pend = l.fila.where((o) => o['erro'] == null).length;
    return Cartao(
      key: const Key('cartao-sync'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text('Sincronização', style: titulo(17))), const StatusSync(claro: false)]),
        const SizedBox(height: 6),
        Text(
          [
            l.online ? 'Online' : 'Sem internet',
            l.tempoReal ? 'tempo real ligado' : 'tempo real desligado',
            '$pend na fila',
            if (l.atrasoSeg() > 0) 'mais antiga há ${haQuanto(DateTime.now().subtract(Duration(seconds: l.atrasoSeg())).toIso8601String())}',
            if (l.vigia.okEm != null) 'conferido ${haQuanto(l.vigia.okEm!)}',
          ].join(' · '),
          style: const TextStyle(color: Cores.sub),
        ),
        if (l.vigia.faltandoServidor + l.vigia.faltandoAparelho > 0)
          Text('Diferença: ${l.vigia.faltandoServidor} faltando no servidor, ${l.vigia.faltandoAparelho} faltando aqui.', style: const TextStyle(color: Cores.alerta)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            key: const Key('reenviar-tudo'),
            onPressed: l.vigiando
                ? null
                : () async {
                    final r = await l.reenviarTudo();
                    if (context.mounted) {
                      context.aviso(r == null ? 'Sem internet agora — tento de novo sozinho.' : 'Conferido: ${r.reenviadas} reenviada(s), ${r.baixadas} baixada(s).');
                    }
                  },
            icon: const Icon(Icons.sync),
            label: Text(l.vigiando ? 'Conferindo…' : 'Reenviar tudo'),
          ),
          OutlinedButton.icon(onPressed: () => unawaited(l.reconectar()), icon: const Icon(Icons.refresh), label: const Text('Recarregar')),
        ]),
        for (final o in erros)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.error_outline, color: Cores.erro),
            title: Text('${o['tipo']}: ${o['erro']}'),
            subtitle: Text('${horaSP(o['criado_em'])} · ${o['tentativas']} tentativa(s)'),
            trailing: Wrap(children: [
              IconButton(tooltip: 'Tentar de novo', onPressed: () => l.tentarDeNovo(o['id']), icon: const Icon(Icons.replay)),
              IconButton(
                tooltip: 'Descartar',
                onPressed: () async {
                  if (await confirmar(context, 'Descartar esta operação? Ela não vai para o servidor.', sim: 'Descartar')) l.descartarOp(o['id']);
                },
                icon: const Icon(Icons.delete_outline),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _Convites extends StatefulWidget {
  const _Convites();
  @override
  State<_Convites> createState() => _ConvitesState();
}

class _ConvitesState extends State<_Convites> {
  Linha? convite;
  String papel = 'caixa';
  bool ocupado = false;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final cod = convite?['codigo'] as String?;
    return Cartao(
      key: const Key('convites'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Ligar outro aparelho', style: titulo(17)),
        const Text('Celulares com o APK entram sozinhos como Caixa (lojas de teste). Para o PC, a web ou para fazer outro Admin, gere um convite (vale 10 minutos).', style: TextStyle(color: Cores.sub)),
        const SizedBox(height: 8),
        Row(children: [
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'caixa', label: Text('Caixa')), ButtonSegment(value: 'admin', label: Text('Admin'))],
            selected: {papel},
            onSelectionChanged: (s) => setState(() => papel = s.first),
            showSelectedIcon: false,
          ),
          const SizedBox(width: 10),
          FilledButton(
            key: const Key('gerar-convite'),
            onPressed: ocupado
                ? null
                : () async {
                    setState(() => ocupado = true);
                    try {
                      final c = await l.criarConvite(papel);
                      setState(() => convite = c);
                    } catch (e) {
                      if (context.mounted) context.aviso(Loja_msg(e), erro: true);
                    }
                    if (mounted) setState(() => ocupado = false);
                  },
            child: const Text('Gerar convite'),
          ),
        ]),
        if (cod != null) ...[
          const SizedBox(height: 12),
          Center(child: Container(color: Colors.white, padding: const EdgeInsets.all(8), child: QrImageView(data: cod, size: 180))),
          Center(child: SelectableText(cod, key: const Key('codigo-convite'), style: titulo(24))),
          Center(child: Text('Expira às ${horaSP(convite!['expira_em'])}', style: const TextStyle(color: Cores.sub))),
        ],
      ]),
    );
  }
}

class _Aparelhos extends StatelessWidget {
  const _Aparelhos();
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final lista = l.aparelhos.values.toList()..sort((a, b) => (b['ultimo_acesso'] ?? '').compareTo(a['ultimo_acesso'] ?? ''));
    return Cartao(
      key: const Key('aparelhos'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Aparelhos (${lista.length})', style: titulo(17)),
        for (final a in lista.take(40))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(a['plataforma'] == 'android' ? Icons.smartphone : Icons.computer, color: a['bloqueado'] == true ? Cores.erro : Cores.berinjela),
            title: Text('${a['nome']}${a['uid'] == l.uid ? ' (este)' : ''}'),
            subtitle: Text([
              a['papel'] == 'admin' ? 'Admin' : 'Caixa',
              if (a['bloqueado'] == true) 'bloqueado',
              if (a['operador'] != null) 'no caixa: ${a['operador']}',
              if (a['sync_em'] != null) 'sinal ${haQuanto(a['sync_em'])}',
              if (n0(a['pendentes']) > 0) '${a['pendentes']} na fila',
            ].join(' · ')),
            trailing: a['uid'] == l.uid
                ? null
                : PopupMenuButton<String>(
                    onSelected: (v) async {
                      try {
                        switch (v) {
                          case 'admin':
                            await l.definirAparelho(a['uid'], 'admin', null);
                          case 'caixa':
                            await l.definirAparelho(a['uid'], 'caixa', null);
                          case 'bloquear':
                            await l.definirAparelho(a['uid'], null, a['bloqueado'] != true);
                          case 'renomear':
                            if (context.mounted) await TelaAjustes._renomear(context, a['uid'], a['nome']);
                        }
                      } catch (e) {
                        if (context.mounted) context.aviso(Loja_msg(e), erro: true);
                      }
                    },
                    itemBuilder: (_) => [
                      if (a['papel'] != 'admin') const PopupMenuItem(value: 'admin', child: Text('Tornar Admin')),
                      if (a['papel'] == 'admin') const PopupMenuItem(value: 'caixa', child: Text('Tornar Caixa')),
                      PopupMenuItem(value: 'bloquear', child: Text(a['bloqueado'] == true ? 'Desbloquear' : 'Bloquear')),
                      const PopupMenuItem(value: 'renomear', child: Text('Renomear')),
                    ],
                  ),
          ),
      ]),
    );
  }
}

class _Margem extends StatefulWidget {
  const _Margem();
  @override
  State<_Margem> createState() => _MargemState();
}

class _MargemState extends State<_Margem> {
  double? margem;
  String? arred;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final m = margem ?? l.margemPadraoLoja;
    final a = arred ?? l.arredondamento;
    return Cartao(
      key: const Key('config-margem'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Margem e arredondamento', style: titulo(17)),
        Row(children: [
          Expanded(child: Slider(value: m.clamp(5, 80), min: 5, max: 80, divisions: 75, label: pct(m), onChanged: (v) => setState(() => margem = v.roundToDouble()))),
          Text(pct(m), style: titulo(18)),
        ]),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: '49_99', label: Text(',49 / ,99')), ButtonSegment(value: 'x9', label: Text('final 9')), ButtonSegment(value: 'nenhum', label: Text('Sem'))],
          selected: {a},
          onSelectionChanged: (s) => setState(() => arred = s.first),
          showSelectedIcon: false,
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('salvar-margem'),
          onPressed: (margem == null && arred == null)
              ? null
              : () {
                  l.enfileirar('config', {...?l.config, 'margem_padrao': m, 'arredondamento': a}..remove('loja_id'));
                  setState(() {
                    margem = null;
                    arred = null;
                  });
                  context.aviso('Margem salva.');
                },
          child: const Text('Salvar'),
        ),
      ]),
    );
  }
}
