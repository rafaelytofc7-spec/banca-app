import 'package:material_ui/material_ui.dart';
import '../nucleo/calc.dart';
import '../nucleo/util.dart';
import '../ui/comum.dart';
import '../ui/tema.dart';

/// Calculadora de preço: custo → margem escolhida (padrão 35%) → preço arredondado (,49/,99).
class Calculadora extends StatelessWidget {
  const Calculadora({super.key, required this.custo, required this.precoAtual, required this.margem, required this.onMargem, this.unidade = 'un', this.onUsar});
  final double? custo;
  final double precoAtual;
  final double margem;
  final ValueChanged<double> onMargem;
  final String unidade;
  final ValueChanged<double>? onUsar;

  @override
  Widget build(BuildContext context) {
    final l = context.loja;
    final sug = precoSugerido(custo, margem, l.arredondamento, l.modoMargem);
    final mAtual = margemDe(precoAtual, custo, l.modoMargem);
    return Container(
      key: const Key('calculadora'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Cores.fundo2, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Calculadora de preço', style: titulo(15)),
          const Spacer(),
          Text('custo ${brl(custo)}/$unidade', style: const TextStyle(color: Cores.sub, fontSize: 13)),
        ]),
        Row(children: [
          Text('Margem ${margem.round()}%', style: const TextStyle(fontWeight: FontWeight.w600)),
          Expanded(
            child: Slider(key: const Key('margem'), value: margem.clamp(0, 90), min: 0, max: 90, divisions: 90, label: '${margem.round()}%', onChanged: (v) => onMargem(v.roundToDouble())),
          ),
        ]),
        Wrap(spacing: 6, children: [for (final m in const [25.0, 30.0, 35.0, 40.0, 50.0]) ChoiceChip(label: Text('${m.round()}%'), selected: margem == m, onSelected: (_) => onMargem(m))]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Preço sugerido', style: TextStyle(fontSize: 12, color: Cores.sub)),
              Text(brl(sug), key: const Key('preco-sugerido'), style: titulo(26, peso: FontWeight.w800, cor: Cores.berinjela)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('atual ${brl(precoAtual)}', style: const TextStyle(fontSize: 13)),
            Text('margem atual ${pct(mAtual)}', style: TextStyle(fontSize: 12, color: (mAtual ?? 100) < 15 ? Cores.erro : Cores.sub)),
          ]),
        ]),
        if (onUsar != null && sug != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton(key: const Key('usar-sugerido'), onPressed: () => onUsar!(sug), child: Text('Usar ${brl(sug)}')),
          ),
      ]),
    );
  }
}
