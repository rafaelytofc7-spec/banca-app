import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../nucleo/contas.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';

/// Abre a calculadora por cima do Caixa (o carrinho continua lá), já com o total da venda.
Future<void> abrirCalculadora(BuildContext context, {double? totalVenda}) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => Scaffold(backgroundColor: Cores.fundo, body: TelaCalculadora(totalVenda: totalVenda, comoRota: true))),
    );

enum _Alvo { conta, pago }

/// Calculadora + troco na mesma tela: o resultado da conta é o total do troco (ao vivo);
/// depois é só tocar no que o cliente pagou. Histórico local, apaga cada item em 10 minutos.
class TelaCalculadora extends StatefulWidget {
  const TelaCalculadora({super.key, this.totalVenda, this.comoRota = false});
  final double? totalVenda;
  final bool comoRota;
  @override
  State<TelaCalculadora> createState() => _TelaCalculadoraState();
}

class _TelaCalculadoraState extends State<TelaCalculadora> with WidgetsBindingObserver {
  final conta = Expressao(centavos: true);
  final pagoDigitado = Expressao(centavos: true);
  final notas = <int>[]; // notas tocadas (centavos)
  _Alvo alvo = _Alvo.conta;
  bool daVenda = false;
  bool _trocoSalvo = false;
  bool _aposIgual = false; // número digitado depois do "=" começa conta nova
  late final HistoricoCalc _h = context.lojaSemOuvir.historicoCalc;
  Timer? _relogio;
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final t = widget.totalVenda;
    if (t != null && t > 0) {
      conta.definir((t * 100).round());
      daVenda = true;
    }
    final h = _h;
    _sub = h.mudou.listen((_) => mounted ? setState(() {}) : null);
    unawaited(h.carregar().then((_) => mounted ? setState(() {}) : null));
    // contagem "apaga em X min" e limpeza automática
    _relogio = Timer.periodic(const Duration(seconds: 15), (_) async {
      await h.purgar();
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_h.purgar());
  }

  @override
  void dispose() {
    _salvarTroco();
    WidgetsBinding.instance.removeObserver(this);
    _relogio?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  // ------------- valores -------------
  int get totalC => conta.resultado ?? 0;
  int get pagoC => pagoDigitado.vazia ? notas.fold(0, (s, n) => s + n) : (pagoDigitado.resultado ?? 0);
  bool get temPago => pagoC > 0;
  int get trocoC => trocoCentavos(totalC, pagoC);

  void _mudouTroco() => _trocoSalvo = false;

  void _tecla(String k) {
    final aposIgual = _aposIgual;
    _aposIgual = false;
    setState(() {
      if (alvo == _Alvo.pago) {
        switch (k) {
          case 'C':
            pagoDigitado.limpar();
            notas.clear();
          case '⌫':
            pagoDigitado.apagar();
          case '=':
            alvo = _Alvo.conta;
          default:
            if (RegExp(r'^[0-9,]$').hasMatch(k)) {
              notas.clear();
              pagoDigitado.digito(k);
            } else if (k == '00') {
              notas.clear();
              pagoDigitado
                ..digito('0')
                ..digito('0');
            }
        }
        _mudouTroco();
        return;
      }
      switch (k) {
        case 'C':
          _salvarTroco();
          if (!temPago && conta.temConta && conta.resultado != null) {
            unawaited(_h.adicionar(tipo: 'conta', texto: conta.texto, resultado: conta.resultado));
          }
          conta.limpar();
          daVenda = false;
        case '⌫':
          conta.apagar();
          daVenda = false;
        case '%':
          conta.porcento();
        case '=':
          _igual();
        case '+' || '−' || '×' || '÷':
          conta.operador(k);
          daVenda = false;
        case '00':
          if (aposIgual) conta.limpar();
          conta
            ..digito('0')
            ..digito('0');
        default:
          if (aposIgual) conta.limpar();
          conta.digito(k);
          daVenda = false;
      }
      _mudouTroco();
    });
  }

  void _igual() {
    final r = conta.resultado;
    if (r == null) return;
    if (conta.temConta) {
      unawaited(_h.adicionar(tipo: 'conta', texto: '${conta.texto} =', resultado: r));
    }
    conta.definir(r);
    _aposIgual = true;
  }

  void _nota(int c) => setState(() {
        pagoDigitado.limpar();
        notas.add(c);
        alvo = _Alvo.conta;
        _mudouTroco();
      });

  void _exato() => setState(() {
        pagoDigitado.limpar();
        notas
          ..clear()
          ..add(totalC);
        _mudouTroco();
      });

  /// Grava o troco no histórico (uma vez por troco).
  void _salvarTroco() {
    if (_trocoSalvo || !temPago || totalC <= 0) return;
    _trocoSalvo = true;
    unawaited(_h.adicionar(
      tipo: 'troco',
      texto: conta.temConta ? conta.texto : 'Venda',
      total: totalC,
      pago: pagoC,
      troco: trocoC,
    ));
  }

  void _novoCliente() => setState(() {
        _salvarTroco();
        conta.limpar();
        pagoDigitado.limpar();
        notas.clear();
        alvo = _Alvo.conta;
        daVenda = false;
        _trocoSalvo = false;
      });

  // ------------- tela -------------
  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final topo = largo
        ? Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: Row(children: [
              Expanded(child: Text('Calculadora e troco', style: titulo(28))),
              if (widget.comoRota) IconButton(key: const Key('calc-fechar'), onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ]),
          )
        : Topo(titulo_: 'Calculadora e troco', acoes: [
            if (widget.comoRota)
              IconButton(key: const Key('calc-fechar'), onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white)),
          ]);
    if (largo) {
      return Column(children: [
        topo,
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 420,
              child: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 12, 24), children: [_visor(), const SizedBox(height: 10), _teclado()]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 24, 24), children: [_troco(), const SizedBox(height: 14), _historico()]),
            ),
          ]),
        ),
      ]);
    }
    return Column(children: [
      topo,
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 24), children: [
          _visor(),
          const SizedBox(height: 8),
          _troco(compacto: true),
          const SizedBox(height: 8),
          _teclado(altura: 54),
          const SizedBox(height: 14),
          _historico(),
        ]),
      ),
    ]);
  }

  Widget _visor() {
    final r = conta.resultado;
    final ativo = alvo == _Alvo.conta;
    return GestureDetector(
      onTap: () => setState(() => alvo = _Alvo.conta),
      child: Container(
        key: const Key('calc-visor'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
        decoration: BoxDecoration(
          color: Cores.tinta,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: ativo ? Cores.lima : Colors.transparent, width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(children: [
            Text(daVenda ? 'TOTAL DA VENDA' : 'CONTA = TOTAL DO TROCO', style: titulo(11, peso: FontWeight.w700, cor: Cores.lima)),
            const Spacer(),
            Flexible(
              child: Text(conta.vazia ? '0' : conta.texto,
                  key: const Key('calc-expressao'), maxLines: 2, textAlign: TextAlign.right, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 16)),
            ),
          ]),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(r == null && !conta.vazia ? 'Erro (÷ 0)' : brlC(r ?? 0), key: const Key('calc-resultado'), style: titulo(40, peso: FontWeight.w800, cor: Colors.white)),
          ),
        ]),
      ),
    );
  }

  Widget _troco({bool compacto = false}) {
    final falta = temPago && trocoC < 0;
    final decomp = decomporTroco(trocoC);
    final pagoTxt = !pagoDigitado.vazia ? numBr(pagoDigitado.tokens.first) : (notas.length > 1 ? notas.map((n) => centavosParaTexto(n)).join(' + ') : null);
    final caixaPago = _caixinha('Pago', temPago ? brlC(pagoC) : '—', pagoTxt ?? (alvo == _Alvo.pago ? 'digite no teclado' : 'toque p/ digitar'),
        key: const Key('troco-pago'), onTap: () => setState(() => alvo = _Alvo.pago), ativo: alvo == _Alvo.pago);
    final notasTxt = temPago && trocoC > 0
        ? [for (final e in decomp.partes.entries) '${e.value}× ${nomeCedula(e.key)}', if (decomp.resto > 0) '+ ${decomp.resto}¢'].join(' · ')
        : null;
    final resultado = Container(
      key: const Key('troco-resultado'),
      padding: EdgeInsets.symmetric(vertical: compacto ? 8 : 12, horizontal: compacto ? 10 : 14),
      decoration: BoxDecoration(
        color: !temPago ? Cores.fundo2 : (falta ? Cores.tangerina.withValues(alpha: 0.15) : Cores.lima.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(compacto ? 16 : 18),
      ),
      child: Column(crossAxisAlignment: compacto ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
        Text(falta ? 'FALTA' : 'TROCO', style: titulo(compacto ? 11 : 13, peso: FontWeight.w700, cor: falta ? Cores.tangerina : Cores.berinjela)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            !temPago ? (compacto ? '—' : 'toque no valor pago') : brlC(trocoC.abs()),
            key: const Key('troco-valor'),
            style: titulo(!temPago ? 20 : (compacto ? 30 : 46), peso: FontWeight.w800, cor: falta ? Cores.erro : Cores.tinta),
          ),
        ),
        if (falta) Text('falta ${brlC(-trocoC)}', style: const TextStyle(color: Cores.erro, fontWeight: FontWeight.w600, fontSize: 12)),
        if (notasTxt != null && !compacto)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(notasTxt, key: const Key('troco-notas'), textAlign: TextAlign.center, style: const TextStyle(color: Cores.sub, fontSize: 13)),
          ),
      ]),
    );
    Widget chip(String txt, Key k, VoidCallback? f, {bool destaque = false}) => ActionChip(
          key: k,
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: compacto ? 8 : 10),
          backgroundColor: destaque ? Cores.lima.withValues(alpha: 0.5) : Cores.fundo2,
          side: BorderSide.none,
          label: Text(txt, style: titulo(16, peso: FontWeight.w700, cor: destaque ? Cores.tinta : Cores.berinjela)),
          onPressed: f,
        );
    final chips = [
      for (final v in [2, 5, 10, 20, 50, 100, 200]) chip('R\$ $v', Key('nota-$v'), () => _nota(v * 100)),
      chip('Valor exato', const Key('nota-exato'), totalC > 0 ? _exato : null, destaque: true),
    ];
    final botoes = Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          key: const Key('pago-limpar'),
          style: OutlinedButton.styleFrom(minimumSize: Size(0, compacto ? 44 : 48)),
          onPressed: temPago ? () => setState(() {
                notas.clear();
                pagoDigitado.limpar();
                _mudouTroco();
              }) : null,
          icon: const Icon(Icons.backspace_outlined, size: 18),
          label: const Text('Zerar pago'),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: FilledButton.icon(
          key: const Key('novo-cliente'),
          style: FilledButton.styleFrom(backgroundColor: Cores.berinjela, minimumSize: Size(0, compacto ? 44 : 48)),
          onPressed: (conta.vazia && !temPago) ? null : _novoCliente,
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
          label: const Text('Próximo cliente'),
        ),
      ),
    ]);
    return Container(
      key: const Key('troco'),
      padding: EdgeInsets.all(compacto ? 10 : 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Cores.fundo3)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: compacto
          ? [
              // celular: o total é o próprio visor da calculadora; aqui só pago → troco
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: caixaPago),
                  const SizedBox(width: 8),
                  Expanded(child: resultado),
                ]),
              ),
              if (notasTxt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Dar: $notasTxt', key: const Key('troco-notas'), textAlign: TextAlign.center, style: const TextStyle(color: Cores.sub, fontSize: 12)),
                ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 6), child: c)]),
              ),
              const SizedBox(height: 8),
              botoes,
            ]
          : [
              Row(children: [
                Expanded(child: _caixinha('Total', brlC(totalC), daVenda ? 'da venda' : 'da calculadora', key: const Key('troco-total'), onTap: () => setState(() => alvo = _Alvo.conta), ativo: alvo == _Alvo.conta)),
                const SizedBox(width: 8),
                Expanded(child: caixaPago),
              ]),
              const SizedBox(height: 10),
              resultado,
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: chips),
              const SizedBox(height: 8),
              botoes,
            ]),
    );
  }

  Widget _caixinha(String rotulo, String valor, String sub, {required Key key, required VoidCallback onTap, required bool ativo}) => Material(
        key: key,
        color: ativo ? Cores.berinjela.withValues(alpha: 0.08) : Cores.fundo,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: ativo ? Cores.berinjela : Cores.fundo3, width: ativo ? 2 : 1)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rotulo.toUpperCase(), style: titulo(11, peso: FontWeight.w700, cor: Cores.sub)),
              FittedBox(fit: BoxFit.scaleDown, child: Text(valor, style: titulo(22, peso: FontWeight.w800, cor: Cores.tinta))),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cores.sub, fontSize: 12)),
            ]),
          ),
        ),
      );

  Widget _teclado({double altura = 60}) {
    const linhas = [
      ['C', '⌫', '%', '÷'],
      ['7', '8', '9', '×'],
      ['4', '5', '6', '−'],
      ['1', '2', '3', '+'],
      [',', '0', '00', '='],
    ];
    final pago = alvo == _Alvo.pago;
    return Column(key: const Key('calc-teclado'), children: [
      if (pago)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('Digitando o valor PAGO — toque em "=" para voltar à conta', style: titulo(13, peso: FontWeight.w600, cor: Cores.berinjela)),
        ),
      for (final l in linhas)
        Row(children: [
          for (final k in l)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: SizedBox(
                  height: altura,
                  child: _botao(k, desligado: (pago && const {'%', '÷', '×', '−', '+'}.contains(k)) || (k == ',' && !(pago ? pagoDigitado : conta).aceitaVirgula)),
                ),
              ),
            ),
        ]),
    ]);
  }

  Widget _botao(String k, {bool desligado = false}) {
    final op = const {'÷', '×', '−', '+', '%'}.contains(k);
    final igual = k == '=';
    final limpar = k == 'C' || k == '⌫';
    final fundo = igual ? Cores.tangerina : (op ? Cores.berinjela : (limpar ? Cores.fundo3 : Colors.white));
    final cor = igual || op ? Colors.white : Cores.tinta;
    return Material(
      color: desligado ? Cores.fundo2 : fundo,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: Key('calc-$k'),
        borderRadius: BorderRadius.circular(16),
        onTap: desligado ? null : () => _tecla(k),
        child: Center(
          child: k == '⌫'
              ? const Icon(Icons.backspace_outlined, color: Cores.tinta)
              : Text(k, style: titulo(24, peso: FontWeight.w700, cor: desligado ? Cores.sub : cor)),
        ),
      ),
    );
  }

  Widget _historico() => HistoricoCalcPainel(
        onUsar: (c) => setState(() {
          conta.definir(c);
          alvo = _Alvo.conta;
          daVenda = false;
          _mudouTroco();
        }),
      );

}


/// Histórico local da calculadora/troco (apaga cada item 10 min depois). Usado no Caixa e na Calculadora.
class HistoricoCalcPainel extends StatefulWidget {
  const HistoricoCalcPainel({super.key, this.onUsar, this.fundo = Cores.fundo2});
  final ValueChanged<int>? onUsar;
  final Color fundo;
  @override
  State<HistoricoCalcPainel> createState() => _HistoricoCalcPainelState();
}

class _HistoricoCalcPainelState extends State<HistoricoCalcPainel> {
  late final HistoricoCalc h = context.lojaSemOuvir.historicoCalc;
  Timer? _relogio;
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = h.mudou.listen((_) => mounted ? setState(() {}) : null);
    unawaited(h.carregar().then((_) => mounted ? setState(() {}) : null));
    _relogio = Timer.periodic(const Duration(seconds: 15), (_) async {
      await h.purgar();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  String _hora(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('calc-historico'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: widget.fundo, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Histórico', style: titulo(17))),
            TextButton.icon(
              key: const Key('historico-limpar'),
              onPressed: h.itens.isEmpty ? null : () async {
                await h.limpar();
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Limpar'),
            ),
          ]),
          const Text('Só neste aparelho. Cada conta some sozinha 10 minutos depois.', style: TextStyle(color: Cores.sub, fontSize: 12)),
          const SizedBox(height: 6),
          if (h.itens.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Nada nos últimos 10 minutos.', style: TextStyle(color: Cores.sub)))
          else
            for (final i in h.itens)
              Padding(
                key: Key('hist-${i.id}'),
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(i.tipo == 'troco' ? Icons.payments_outlined : Icons.calculate_outlined, color: Cores.berinjela, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (i.tipo == 'troco') ...[
                        Text(
                          i.troco! >= 0 ? 'Troco ${brlC(i.troco!)}' : 'Faltou ${brlC(-i.troco!)}',
                          style: titulo(15, peso: FontWeight.w700, cor: i.troco! >= 0 ? Cores.tinta : Cores.erro),
                        ),
                        Text('Total ${brlC(i.total!)} · pago ${brlC(i.pago!)}${i.texto != 'Venda' ? ' · ${i.texto}' : ''}',
                            style: const TextStyle(color: Cores.sub, fontSize: 13)),
                      ] else ...[
                        Text(i.texto, style: const TextStyle(color: Cores.sub, fontSize: 13)),
                        Text(brlC(i.resultado ?? 0), style: titulo(15, peso: FontWeight.w700)),
                      ],
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(_hora(i.criado), style: const TextStyle(color: Cores.sub, fontSize: 12)),
                    Text('apaga em ${h.minutosRestantes(i)} min', style: const TextStyle(color: Cores.tangerina, fontSize: 11, fontWeight: FontWeight.w600)),
                    if (i.tipo == 'conta' && widget.onUsar != null)
                      InkWell(
                        onTap: () => widget.onUsar!(i.resultado ?? 0),
                        child: const Padding(padding: EdgeInsets.only(top: 2), child: Text('usar', style: TextStyle(color: Cores.berinjela, fontWeight: FontWeight.w700, fontSize: 12))),
                      ),
                  ]),
                ]),
              ),
        ]),
      );
}

/// Abre o histórico numa folha de baixo (botão no Caixa).
Future<void> mostrarHistoricoCalc(BuildContext context, {ValueChanged<int>? onUsar}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Cores.fundo,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(14, 0, 14, 24), children: [
          HistoricoCalcPainel(
            fundo: Colors.white,
            onUsar: onUsar == null
                ? null
                : (v) {
                    Navigator.pop(c);
                    onUsar(v);
                  },
          ),
        ]),
      ),
    );
