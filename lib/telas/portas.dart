import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../nucleo/atualizador.dart';
import '../nucleo/config.dart';
import '../ui/comum.dart';
import '../ui/leitor.dart';
import '../ui/tema.dart';

class FundoMarca extends StatelessWidget {
  const FundoMarca({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Cores.berinjela,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: child),
            ),
          ),
        ),
      );
}

class Carregando extends StatelessWidget {
  const Carregando({super.key});
  @override
  Widget build(BuildContext context) => FundoMarca(
        child: Column(children: [
          ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/img/logo-512.png', width: 110)),
          const SizedBox(height: 16),
          Text('Banca', style: titulo(40, peso: FontWeight.w800, cor: Colors.white)),
          const SizedBox(height: 16),
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Cores.lima, strokeWidth: 3)),
        ]),
      );
}

class LigarAparelho extends StatefulWidget {
  const LigarAparelho({super.key});
  @override
  State<LigarAparelho> createState() => _LigarAparelhoState();
}

class _LigarAparelhoState extends State<LigarAparelho> {
  final c = TextEditingController();
  bool ocupado = false;

  Future<void> ir(String cod) async {
    if (cod.trim().isEmpty) return;
    setState(() => ocupado = true);
    await context.lojaSemOuvir.usarCodigo(cod);
    if (mounted) setState(() => ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final celular = l.plataforma == 'android';
    return FundoMarca(
      child: Column(key: const Key('ligar-aparelho'), children: [
        ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.asset('assets/img/logo-512.png', width: 84)),
        const SizedBox(height: 14),
        Text('Ligar este aparelho', style: titulo(26, cor: Colors.white)),
        const SizedBox(height: 10),
        Text(
          celular
              ? 'Não deu para entrar sozinho como Caixa em ${Config.nomeLoja}. Peça um convite (QR) a um Admin ou use o código de recuperação.'
              : 'Para usar ${Config.nomeLoja} aqui, abra o Banca num aparelho Admin, vá em Ajustes → Ligar outro aparelho e leia o QR ou digite o código. O código de recuperação (Admin) também funciona.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        const SizedBox(height: 18),
        TextField(
          key: const Key('ligar-codigo'),
          controller: c,
          textAlign: TextAlign.center,
          textCapitalization: TextCapitalization.characters,
          style: titulo(20, peso: FontWeight.w600),
          decoration: const InputDecoration(hintText: 'CÓDIGO'),
          onSubmitted: ir,
        ),
        if (l.erroEntrada != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xFFFFE3E3), borderRadius: BorderRadius.circular(12)),
              child: Text(l.erroEntrada!, key: const Key('erro-entrada'), style: const TextStyle(color: Cores.erro, fontWeight: FontWeight.w600)),
            ),
          ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
              onPressed: () async {
                final q = await lerCodigo(context, tituloTela: 'Ler QR do convite');
                if (q != null) {
                  c.text = q;
                  await ir(q);
                }
              },
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Ler QR'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              key: const Key('ligar-entrar'),
              style: FilledButton.styleFrom(backgroundColor: Cores.tangerina),
              onPressed: ocupado ? null : () => ir(c.text),
              child: Text(ocupado ? 'Entrando…' : 'Entrar'),
            ),
          ),
        ]),
      ]),
    );
  }
}

class NovaVersao extends StatefulWidget {
  const NovaVersao({super.key, this.atualizador});
  final Atualizador? atualizador;
  @override
  State<NovaVersao> createState() => _NovaVersaoState();
}

class _NovaVersaoState extends State<NovaVersao> {
  late final Atualizador at = widget.atualizador ?? Atualizador();
  Timer? _t;
  bool _mesmoAssim = false, _recarregando = false;

  @override
  void initState() {
    super.initState();
    at.addListener(_r);
    // Web: assim que a fila esvaziar, recarrega sozinho para a versão nova (tenta de novo a cada 30 s).
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tentarRecarregar());
      _t = Timer.periodic(const Duration(seconds: 30), (_) => _tentarRecarregar());
    }
  }

  void _r() => mounted ? setState(() {}) : null;

  Future<void> _tentarRecarregar() async {
    if (!mounted) return;
    final l = context.loja;
    if (l.pendentesEnvio > 0 && l.online && !_mesmoAssim) {
      unawaited(l.enviarFila());
      return;
    }
    final alvo = (l.versaoExigida?['minima'] as num?)?.toInt() ?? 0;
    final foi = await recarregarNovaVersao(alvo);
    if (mounted) setState(() => _recarregando = foi);
  }

  @override
  void dispose() {
    _t?.cancel();
    at.removeListener(_r);
    if (widget.atualizador == null) at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final v = l.versaoExigida;
    final pend = l.pendentesEnvio;
    final esperandoFila = pend > 0 && l.online && !_mesmoAssim;
    final pagina = paginaDaVersao(v);
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final nome = v?['nome_atual'] ?? v?['minima'] ?? 'nova';
    return FundoMarca(
      child: Column(key: const Key('nova-versao'), children: [
        const Icon(Icons.system_update, color: Cores.lima, size: 64),
        const SizedBox(height: 12),
        Text('Atualize o Banca', style: titulo(26, cor: Colors.white), textAlign: TextAlign.center),
        const SizedBox(height: 10),
        Text(
          'Este aparelho está na versão ${Config.versaoNome}. A loja passou a exigir a versão $nome. '
          'Para todo mundo trabalhar com a mesma versão, o app fica pausado até atualizar.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        if (pend > 0)
          Padding(
            key: const Key('nova-versao-fila'),
            padding: const EdgeInsets.only(top: 14),
            child: Column(children: [
              if (esperandoFila) const LinearProgressIndicator(color: Cores.lima, backgroundColor: Colors.white24),
              const SizedBox(height: 8),
              Text(
                esperandoFila
                    ? 'Enviando $pend registro(s) deste aparelho antes de atualizar…'
                    : '$pend registro(s) ficam guardados neste aparelho e sobem sozinhos depois da atualização (atualizar não apaga nada).',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
              if (esperandoFila)
                TextButton(
                  onPressed: () => setState(() => _mesmoAssim = true),
                  child: const Text('Atualizar mesmo assim', style: TextStyle(color: Colors.white70)),
                ),
            ]),
          ),
        const SizedBox(height: 18),
        if (android) ..._android(v, esperandoFila, pagina),
        if (kIsWeb) ...[
          FilledButton.icon(
            key: const Key('recarregar'),
            style: FilledButton.styleFrom(backgroundColor: Cores.tangerina, minimumSize: const Size(260, 56)),
            onPressed: esperandoFila ? null : () async {
              final alvo = (v?['minima'] as num?)?.toInt() ?? 0;
              await recarregarNovaVersao(alvo, forcar: true);
            },
            icon: const Icon(Icons.refresh),
            label: Text(_recarregando ? 'Abrindo a versão nova…' : 'Abrir a versão nova'),
          ),
        ],
        if (!android && !kIsWeb && pagina != null)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Cores.tangerina, minimumSize: const Size(260, 56)),
            onPressed: () => launchUrl(Uri.parse(pagina), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.download),
            label: const Text('Baixar a nova versão'),
          ),
        TextButton(onPressed: () => l.checarVersao(), child: const Text('Já atualizei — verificar de novo', style: TextStyle(color: Colors.white70))),
      ]),
    );
  }

  List<Widget> _android(Map<String, dynamic>? v, bool esperandoFila, String? pagina) {
    final baixando = at.estado == EstadoAtualizacao.baixando;
    return [
      FilledButton.icon(
        key: const Key('atualizar-agora'),
        style: FilledButton.styleFrom(backgroundColor: Cores.tangerina, minimumSize: const Size(260, 56)),
        onPressed: (esperandoFila || baixando) ? null : () => at.atualizar(v),
        icon: const Icon(Icons.download),
        label: Text(baixando ? 'Baixando… ${at.progresso}%' : 'Atualizar agora'),
      ),
      if (baixando || at.estado == EstadoAtualizacao.instalando) ...[
        const SizedBox(height: 12),
        LinearProgressIndicator(value: at.progresso / 100, color: Cores.lima, backgroundColor: Colors.white24, minHeight: 8),
        const SizedBox(height: 6),
        Text(
          at.estado == EstadoAtualizacao.instalando
              ? 'Abrindo o instalador do Android… toque em "Atualizar"/"Instalar".'
              : 'Baixando a versão nova (${at.progresso}%). Não feche o app.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
      ],
      if (at.estado == EstadoAtualizacao.erro && at.erro != null) ...[
        const SizedBox(height: 10),
        Text(at.erro!, key: const Key('atualizar-erro'), textAlign: TextAlign.center, style: const TextStyle(color: Cores.tangerina)),
        TextButton(
          onPressed: () => at.atualizar(v, usarUniversal: true),
          child: const Text('Tentar com o arquivo completo', style: TextStyle(color: Colors.white)),
        ),
      ],
      if (pagina != null)
        TextButton.icon(
          onPressed: () => launchUrl(Uri.parse(pagina), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.open_in_new, color: Colors.white70, size: 18),
          label: const Text('Baixar pelo navegador', style: TextStyle(color: Colors.white70)),
        ),
    ];
  }
}

class AparelhoBloqueado extends StatelessWidget {
  const AparelhoBloqueado({super.key});
  @override
  Widget build(BuildContext context) => FundoMarca(
        child: Column(children: [
          const Icon(Icons.block, color: Cores.tangerina, size: 64),
          const SizedBox(height: 12),
          Text('Aparelho bloqueado', style: titulo(26, cor: Colors.white)),
          const SizedBox(height: 10),
          const Text('Um Admin bloqueou este aparelho. Fale com ele para liberar.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
        ]),
      );
}
