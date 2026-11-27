import 'package:banca/nucleo/calendario.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final c = Calendario.deLinhas([
    {'dia': '2026-11-01', 'vendas': 10, 'total': 100.0}, // domingo
    {'dia': '2026-11-02', 'vendas': 5, 'total': 50.0},
    {'dia': '2026-11-08', 'vendas': 4, 'total': 80.0}, // domingo seguinte
    {'dia': '2026-10-31', 'vendas': 1, 'total': 10.0}, // sábado de outubro
    {'dia': '2026-12-01', 'vendas': 2, 'total': 30.0},
  ]);
  test('semana começa no domingo', () {
    expect(diaDe(inicioSemana(dataDe('2026-11-27'))), '2026-11-22');
    expect(diaDe(inicioSemana(dataDe('2026-11-22'))), '2026-11-22');
    expect(diaDe(inicioSemana(dataDe('2026-11-01'))), '2026-11-01');
    final s = c.semana(dataDe('2026-10-25'));
    expect((s.n, s.total), (1, 10.0));
  });
  test('mês: total, ticket médio, média por dia com venda e por semana', () {
    final m = c.mes(2026, 11);
    expect(m.n, 19);
    expect(m.total, 230);
    expect(m.dias, 3);
    expect(m.ticket, closeTo(230 / 19, 1e-9));
    expect(m.mediaDia, closeTo(230 / 3, 1e-9));
    // semanas do mês com venda: 01–07 (150) e 08–14 (80) → 115
    expect(c.mediaSemanaNoMes(2026, 11), 115);
    expect(c.semanasDoMes(2026, 11).length, 5);
  });
  test('ano: total e média por mês com venda', () {
    final a = c.ano(2026);
    expect(a.total, 270);
    expect(a.n, 22);
    expect(c.mediaMesNoAno(2026), 90); // out, nov, dez
    expect(c.anos, [2026]);
    expect((c.geral.n, c.geral.total, c.geral.dias), (22, 270.0, 5));
    expect(c.primeiroDia, '2026-10-31');
  });
}
