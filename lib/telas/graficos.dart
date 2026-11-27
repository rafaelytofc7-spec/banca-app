import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import '../ui/tema.dart';

const coresSerie = [Cores.berinjela, Cores.tangerina, Cores.ok, Cores.alerta, Cores.berinjela2, Cores.erro];

class GraficoBarras extends StatelessWidget {
  const GraficoBarras({super.key, required this.rotulos, required this.valores, this.destaque, this.altura = 200});
  final List<String> rotulos;
  final List<double> valores;
  final int? destaque;
  final double altura;
  @override
  Widget build(BuildContext context) {
    final maxV = valores.fold<double>(0, (a, b) => a > b ? a : b);
    return SizedBox(
      height: altura,
      child: BarChart(BarChartData(
        maxY: maxV <= 0 ? 1 : maxV * 1.15,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (v, m) => Text(v.toInt() < rotulos.length ? rotulos[v.toInt()] : '', style: const TextStyle(fontSize: 10, color: Cores.sub)),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < valores.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(toY: valores[i], width: 16, color: i == destaque ? Cores.tangerina : Cores.berinjela, borderRadius: BorderRadius.circular(6)),
            ]),
        ],
      )),
    );
  }
}

class Serie {
  Serie(this.nome, this.pontos);
  final String nome;
  final List<(double, double)> pontos; // (x = dia índice, y = valor)
}

class GraficoLinhas extends StatelessWidget {
  const GraficoLinhas({super.key, required this.series, required this.rotuloX, this.altura = 240});
  final List<Serie> series;
  final String Function(double) rotuloX;
  final double altura;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: altura,
          child: LineChart(LineChartData(
            gridData: const FlGridData(show: true, drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 44, getTitlesWidget: (v, m) => Text(v.toStringAsFixed(2).replaceAll('.', ','), style: const TextStyle(fontSize: 10, color: Cores.sub)))),
              bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 22, interval: 7, getTitlesWidget: (v, m) => Text(rotuloX(v), style: const TextStyle(fontSize: 10, color: Cores.sub)))),
            ),
            lineBarsData: [
              for (final (i, s) in series.indexed)
                LineChartBarData(
                  spots: [for (final p in s.pontos) FlSpot(p.$1, p.$2)],
                  color: coresSerie[i % coresSerie.length],
                  barWidth: 3,
                  isCurved: false,
                  dotData: const FlDotData(show: true),
                ),
            ],
          )),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 12, children: [
          for (final (i, s) in series.indexed)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, color: coresSerie[i % coresSerie.length]),
              const SizedBox(width: 4),
              Text(s.nome, style: const TextStyle(fontSize: 12)),
            ]),
        ]),
      ]);
}
