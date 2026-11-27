import 'package:material_ui/material_ui.dart';
import '../nucleo/config.dart';
import '../nucleo/loja.dart';
import '../telas/ajustes.dart';
import '../telas/calendario.dart';
import '../telas/caixa.dart';
import '../telas/conta_troco.dart';
import '../telas/chegou.dart';
import '../telas/contagem.dart';
import '../telas/encomendas.dart';
import '../telas/fornecedores.dart';
import '../telas/painel.dart';
import '../telas/portas.dart';
import '../telas/precos.dart';
import '../telas/produtos.dart';
import '../telas/promocoes.dart';
import '../telas/relatorios.dart';
import 'comum.dart';
import 'tema.dart';

enum Tela { painel, calendario, caixa, calculadora, produtos, chegou, encomendas, promocoes, precos, relatorios, fornecedores, contagem, ajustes, mais }

const soAdmin = {Tela.painel, Tela.fornecedores, Tela.contagem, Tela.promocoes, Tela.precos};

const nomesTela = {
  Tela.painel: ('Painel', Icons.dashboard_outlined),
  Tela.calendario: ('Calendário de vendas', Icons.calendar_view_month),
  Tela.caixa: ('Caixa', Icons.point_of_sale),
  Tela.calculadora: ('Calculadora e troco', Icons.calculate_outlined),
  Tela.produtos: ('Produtos', Icons.eco_outlined),
  Tela.chegou: ('Chegou mercadoria', Icons.inventory_2_outlined),
  Tela.encomendas: ('Encomendas', Icons.assignment_outlined),
  Tela.promocoes: ('Promoções', Icons.sell_outlined),
  Tela.precos: ('Preços por fornecedor', Icons.show_chart),
  Tela.relatorios: ('Relatórios', Icons.calendar_month_outlined),
  Tela.fornecedores: ('Fornecedores', Icons.local_shipping_outlined),
  Tela.contagem: ('Contagem de estoque', Icons.fact_check_outlined),
  Tela.ajustes: ('Ajustes', Icons.settings_outlined),
  Tela.mais: ('Mais', Icons.more_horiz),
};

class BancaApp extends StatelessWidget {
  const BancaApp({super.key, required this.loja});
  final Loja loja;
  @override
  Widget build(BuildContext context) => LojaScope(
        loja: loja,
        child: MaterialApp(
          title: 'Banca',
          debugShowCheckedModeBanner: false,
          theme: temaBanca(),
          home: const Raiz(),
        ),
      );
}

class Raiz extends StatelessWidget {
  const Raiz({super.key});
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    return switch (l.fase) {
      Fase.iniciando => const Carregando(),
      Fase.precisaCodigo => const LigarAparelho(),
      Fase.bloqueadoVersao => const NovaVersao(),
      Fase.aparelhoBloqueado => const AparelhoBloqueado(),
      Fase.pronto => const Casca(),
    };
  }
}

/// Navegação: barra de baixo no celular, menu lateral no computador.
class Casca extends StatefulWidget {
  const Casca({super.key});
  @override
  State<Casca> createState() => CascaState();
}

class CascaState extends State<Casca> {
  Tela? tela;
  bool perguntou = false;

  static CascaState? de(BuildContext c) => c.findAncestorStateOfType<CascaState>();
  void ir(Tela t) => setState(() => tela = t);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = context.loja;
    // pergunta o nome de quem está no caixa uma vez — sem travar nada
    if (!perguntou && l.operador.isEmpty && (l.plataforma == 'android' || l.papel == 'caixa')) {
      perguntou = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) perguntarOperador(context);
      });
    }
  }

  Widget corpo(Tela t) => switch (t) {
        Tela.painel => const TelaPainel(),
        Tela.calendario => const TelaCalendario(),
        Tela.caixa => const TelaCaixa(),
        Tela.calculadora => const TelaCalculadora(),
        Tela.produtos => const TelaProdutos(),
        Tela.chegou => const TelaChegou(),
        Tela.encomendas => const TelaEncomendas(),
        Tela.promocoes => const TelaPromocoes(),
        Tela.precos => const TelaPrecos(),
        Tela.relatorios => const TelaRelatorios(),
        Tela.fornecedores => const TelaFornecedores(),
        Tela.contagem => const TelaContagem(),
        Tela.ajustes => const TelaAjustes(),
        Tela.mais => TelaMais(onIr: ir),
      };

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final largo = MediaQuery.sizeOf(context).width >= 900;
    var t = tela ?? (largo && l.admin ? Tela.painel : Tela.caixa);
    if (soAdmin.contains(t) && !l.admin) t = Tela.caixa;
    if (t == Tela.mais && largo) t = Tela.ajustes;
    final conteudo = Column(children: [
      if (Config.ehTeste) const FaixaTeste(),
      const AlertaSync(),
      Expanded(child: KeyedSubtree(key: ValueKey(t), child: corpo(t))),
    ]);
    if (largo) {
      final itens = Tela.values.where((x) => x != Tela.mais && (l.admin || !soAdmin.contains(x))).toList();
      return Scaffold(
        body: Row(children: [
          Container(
            width: 250,
            color: Cores.berinjela,
            child: SafeArea(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 16, 20),
                  child: Row(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.asset('assets/img/logo-512.png', width: 38)),
                    const SizedBox(width: 10),
                    Text('Banca', style: titulo(24, peso: FontWeight.w800, cor: Colors.white)),
                  ]),
                ),
                Expanded(
                  child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                    for (final x in itens)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Material(
                          color: x == t ? Colors.white.withValues(alpha: 0.12) : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          child: ListTile(
                            key: Key('menu-${x.name}'),
                            dense: true,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            leading: Icon(nomesTela[x]!.$2, color: Colors.white, size: 20),
                            title: Text(nomesTela[x]!.$1, style: TextStyle(color: Colors.white, fontWeight: x == t ? FontWeight.w700 : FontWeight.w500)),
                            onTap: () => ir(x),
                          ),
                        ),
                      ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const StatusSync(),
                    const SizedBox(height: 8),
                    Text('${Config.nomeLoja} · ${l.admin ? 'Admin' : 'Caixa'}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    Text('v${Config.versaoNome}', style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  ]),
                ),
              ]),
            ),
          ),
          Expanded(child: conteudo),
        ]),
      );
    }
    const baixo = [Tela.caixa, Tela.produtos, Tela.chegou, Tela.encomendas, Tela.mais];
    final idx = baixo.contains(t) ? baixo.indexOf(t) : 4;
    return Scaffold(
      body: conteudo,
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => ir(baixo[i]),
        destinations: [
          for (final x in baixo)
            NavigationDestination(key: Key('nav-${x.name}'), icon: Icon(nomesTela[x]!.$2), label: x == Tela.chegou ? 'Chegou' : nomesTela[x]!.$1),
        ],
      ),
    );
  }
}

class TelaMais extends StatelessWidget {
  const TelaMais({super.key, required this.onIr});
  final ValueChanged<Tela> onIr;
  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final itens = [Tela.calculadora, Tela.painel, Tela.calendario, Tela.promocoes, Tela.precos, Tela.relatorios, Tela.fornecedores, Tela.contagem, Tela.ajustes]
        .where((x) => l.admin || !soAdmin.contains(x));
    return Column(children: [
      const Topo(titulo_: 'Mais'),
      Expanded(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          for (final x in itens)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Cartao(
                key: Key('mais-${x.name}'),
                onTap: () => onIr(x),
                child: Row(children: [
                  Icon(nomesTela[x]!.$2, color: Cores.berinjela),
                  const SizedBox(width: 12),
                  Expanded(child: Text(nomesTela[x]!.$1, style: titulo(16, peso: FontWeight.w600))),
                  const Icon(Icons.chevron_right, color: Cores.sub),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}
