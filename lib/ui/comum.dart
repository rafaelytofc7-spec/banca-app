import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../nucleo/loja.dart';
import '../nucleo/util.dart';
import 'tema.dart';

/// Dá acesso ao motor da loja para as telas (e redesenha quando ele muda).
class LojaScope extends InheritedNotifier<Loja> {
  const LojaScope({super.key, required Loja loja, required super.child}) : super(notifier: loja);
  static Loja de(BuildContext c, {bool ouvir = true}) => ouvir
      ? c.dependOnInheritedWidgetOfExactType<LojaScope>()!.notifier!
      : (c.getElementForInheritedWidgetOfExactType<LojaScope>()!.widget as LojaScope).notifier!;
}

extension LojaCtx on BuildContext {
  Loja get loja => LojaScope.de(this);
  Loja get lojaSemOuvir => LojaScope.de(this, ouvir: false);
  void aviso(String txt, {bool erro = false}) => ScaffoldMessenger.of(this)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(txt), backgroundColor: erro ? Cores.erro : Cores.tinta));
}

class Cartao extends StatelessWidget {
  const Cartao({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.cor, this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final Color? cor;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: cor ?? Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

class Kpi extends StatelessWidget {
  const Kpi(this.rotulo, this.valor, {super.key, this.detalhe, this.cor, this.corDetalhe});
  final String rotulo, valor;
  final String? detalhe;
  final Color? cor, corDetalhe;
  @override
  Widget build(BuildContext context) => Cartao(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(rotulo, style: const TextStyle(fontSize: 13, color: Cores.sub)),
            const SizedBox(height: 4),
            Text(valor, style: titulo(28, peso: FontWeight.w800, cor: cor)),
            if (detalhe != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(detalhe!, style: TextStyle(fontSize: 12, color: corDetalhe ?? Cores.sub))),
          ]),
        ),
      );
}

class Etiqueta extends StatelessWidget {
  const Etiqueta(this.txt, {super.key, this.cor = Cores.tangerina});
  final String txt;
  final Color cor;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: cor.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(99)),
        child: Text(txt, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color.lerp(cor, Cores.tinta, 0.45))),
      );
}

/// Faixa de "versão de teste" (lojas que não são a principal).
class FaixaTeste extends StatelessWidget {
  const FaixaTeste({super.key});
  @override
  Widget build(BuildContext context) => Container(
        key: const Key('faixa-teste'),
        width: double.infinity,
        color: Cores.lima,
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text('VERSÃO DE TESTE · loja “${context.lojaSemOuvir.loja}”', textAlign: TextAlign.center, style: titulo(11, peso: FontWeight.w700, cor: Cores.tinta)),
      );
}

/// Bolinha + texto da situação da sincronização.
class StatusSync extends StatelessWidget {
  const StatusSync({super.key, this.claro = true});
  final bool claro;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final pend = l.fila.where((o) => o['erro'] == null).length;
    final erros = l.fila.where((o) => o['erro'] != null).length;
    final (cor, txt) = !l.online
        ? (Cores.alerta, pend > 0 ? 'Sem internet · $pend na fila' : 'Sem internet')
        : erros > 0
            ? (Cores.erro, '$erros com erro')
            : pend > 0
                ? (Cores.alerta, l.enviando ? 'Enviando $pend…' : '$pend na fila')
                : l.tempoReal
                    ? (Cores.lima, 'Sincronizado')
                    : (Cores.alerta, 'Conectando…');
    return Container(
      key: const Key('status-sync'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: claro ? Colors.white.withValues(alpha: 0.14) : Colors.white, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(child: Text(txt, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: claro ? Colors.white : Cores.tinta, fontWeight: FontWeight.w500))),
      ]),
    );
  }
}

/// Problemas de sincronização que ainda não se resolveram (para o aviso).
({bool mostrar, int minutos, int faltando, int erros}) problemasSync(Loja l) {
  final atraso = l.atrasoSeg();
  final erros = l.fila.where((o) => o['erro'] != null).length;
  final faltando = l.vigia.faltandoServidor + l.vigia.faltandoAparelho;
  final pend = l.fila.where((o) => o['erro'] == null).length;
  final semConferir = l.vigia.em == null || DateTime.now().difference(DateTime.parse(l.vigia.em!)).inMinutes >= 10;
  final mostrar = (pend > 0 && atraso >= 120) || erros > 0 || (faltando > 0 && pend > 0) || (pend > 0 && semConferir && atraso >= 600);
  return (mostrar: mostrar, minutos: (atraso / 60).floor(), faltando: pend + (faltando > pend ? faltando - pend : 0), erros: erros);
}

/// Aviso "Sincronização atrasada X min / Y faltando / Reenviar".
class AlertaSync extends StatefulWidget {
  const AlertaSync({super.key});
  @override
  State<AlertaSync> createState() => _AlertaSyncState();
}

class _AlertaSyncState extends State<AlertaSync> {
  bool ocupado = false;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final p = problemasSync(l);
    if (!p.mostrar) return const SizedBox.shrink();
    return Container(
      key: const Key('alerta-sync'),
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(color: const Color(0xFFFFF3D6), borderRadius: BorderRadius.circular(18), border: Border.all(color: Cores.alerta, width: 1.5)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.minutos > 0 ? 'Sincronização atrasada ${p.minutos} min' : 'Sincronização com problema', style: titulo(14, peso: FontWeight.w700)),
            Text([if (p.faltando > 0) '${p.faltando} faltando no servidor', if (p.erros > 0) '${p.erros} com erro', if (!l.online) 'sem internet'].join(' · '),
                style: const TextStyle(fontSize: 13)),
          ]),
        ),
        FilledButton(
          key: const Key('reenviar-alerta'),
          style: FilledButton.styleFrom(backgroundColor: Cores.lima, foregroundColor: Cores.tinta, minimumSize: const Size(0, 40)),
          onPressed: ocupado
              ? null
              : () async {
                  setState(() => ocupado = true);
                  final r = await l.reenviarTudo();
                  if (!context.mounted) return;
                  setState(() => ocupado = false);
                  context.aviso(r == null ? 'Sem conexão com o servidor agora.' : 'Conferido: ${r.reenviadas} reenviada(s), ${r.baixadas} baixada(s).');
                },
          child: Text(ocupado ? '…' : 'Reenviar'),
        ),
      ]),
    );
  }
}

/// Pergunta quem está no caixa. Nunca trava nada: dá para fechar e o app sincroniza normalmente.
Future<void> perguntarOperador(BuildContext context) async {
  final l = context.lojaSemOuvir;
  final ctrl = TextEditingController(text: l.operador);
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Quem está no caixa?', style: titulo(20)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('O nome só aparece nas vendas. O app continua sincronizando mesmo sem nome.', style: TextStyle(fontSize: 13, color: Cores.sub)),
        const SizedBox(height: 10),
        if (l.operadoresRecentes.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final r in l.operadoresRecentes)
              ActionChip(label: Text(r), onPressed: () {
                l.definirOperador(r);
                Navigator.pop(c);
              }),
          ]),
        const SizedBox(height: 8),
        TextField(
          key: const Key('nome-operador'),
          controller: ctrl,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(hintText: 'Seu nome', counterText: ''),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) {
              l.definirOperador(v);
              Navigator.pop(c);
            }
          },
        ),
      ]),
      actions: [
        TextButton(key: const Key('operador-agora-nao'), onPressed: () => Navigator.pop(c), child: const Text('Agora não')),
        FilledButton(
          key: const Key('salvar-operador'),
          onPressed: () {
            if (ctrl.text.trim().isNotEmpty) l.definirOperador(ctrl.text);
            Navigator.pop(c);
          },
          child: const Text('Salvar'),
        ),
      ],
    ),
  );
}

/// Campo numérico em formato brasileiro.
class CampoNumero extends StatelessWidget {
  const CampoNumero({super.key, required this.controller, required this.rotulo, this.sufixo, this.onChanged, this.autofocus = false, this.campoKey});
  final TextEditingController controller;
  final String rotulo;
  final String? sufixo;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final Key? campoKey;
  @override
  Widget build(BuildContext context) => TextField(
        key: campoKey,
        controller: controller,
        autofocus: autofocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: InputDecoration(labelText: rotulo, suffixText: sufixo),
        onChanged: onChanged,
      );
}

Future<bool> confirmar(BuildContext context, String pergunta, {String sim = 'Sim'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(pergunta),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(key: const Key('confirmar'), onPressed: () => Navigator.pop(c, true), child: Text(sim)),
        ],
      ),
    ) ??
    false;

class Vazio extends StatelessWidget {
  const Vazio(this.txt, {super.key, this.icone = Icons.inbox_outlined});
  final String txt;
  final IconData icone;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [Icon(icone, size: 40, color: Cores.fundo3), const SizedBox(height: 8), Text(txt, textAlign: TextAlign.center, style: const TextStyle(color: Cores.sub))]),
      );
}

/// Cabeçalho roxo das telas do celular.
class Topo extends StatelessWidget {
  const Topo({super.key, required this.titulo_, this.sub, this.acoes = const []});
  final String titulo_;
  final String? sub;
  final List<Widget> acoes;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(18, MediaQuery.paddingOf(context).top + 14, 12, 16),
        decoration: const BoxDecoration(color: Cores.berinjela, borderRadius: BorderRadius.vertical(bottom: Radius.circular(28))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(titulo_, style: titulo(24, cor: Colors.white))),
            ...acoes,
            const StatusSync(),
          ]),
          if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub!, style: const TextStyle(color: Colors.white70, fontSize: 13))),
        ]),
      );
}

String rotuloForma(String? f) => switch (f) { 'dinheiro' => 'Dinheiro', 'pix' => 'Pix', 'cartao' => 'Cartão', _ => f ?? '—' };
String hojeTxt() => dataCurta(diaSP());
