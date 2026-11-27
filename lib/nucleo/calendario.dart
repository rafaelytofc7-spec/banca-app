/// Calendário de vendas: soma por dia (fuso de São Paulo, só vendas ativas) e agrega em semana, mês e ano.
/// Semana de domingo a sábado (como o calendário de parede).
library;

class Tot {
  Tot([this.n = 0, this.total = 0]);
  int n;
  double total;
  /// dias com pelo menos uma venda
  int dias = 0;
  void somar(int vn, double vt) {
    n += vn;
    total += vt;
    if (vn > 0) dias++;
  }

  double? get ticket => n > 0 ? total / n : null;
  double? get mediaDia => dias > 0 ? total / dias : null;
}

DateTime dataDe(String dia) {
  final p = dia.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]);
}

String diaDe(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Domingo da semana do dia.
DateTime inicioSemana(DateTime d) => DateTime.utc(d.year, d.month, d.day).subtract(Duration(days: d.weekday % 7));
String mesDe(String dia) => dia.substring(0, 7);
int diasNoMes(int ano, int mes) => DateTime.utc(ano, mes + 1, 1).subtract(const Duration(days: 1)).day;

const nomesMes = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
const nomesMesCurto = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const diasSemana = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];

class Calendario {
  /// dia 'AAAA-MM-DD' → (vendas, total)
  final Map<String, ({int n, double total})> dias;
  Calendario(this.dias);

  factory Calendario.deLinhas(Iterable<Map> linhas) => Calendario({
        for (final r in linhas) '${r['dia']}'.substring(0, 10): (n: (r['vendas'] as num).toInt(), total: (r['total'] as num).toDouble()),
      });

  ({int n, double total}) dia(String d) => dias[d] ?? (n: 0, total: 0);

  Tot somaEntre(DateTime de, DateTime ate) {
    final t = Tot();
    for (var d = de; !d.isAfter(ate); d = d.add(const Duration(days: 1))) {
      final x = dia(diaDe(d));
      t.somar(x.n, x.total);
    }
    return t;
  }

  Tot semana(DateTime domingo) => somaEntre(domingo, domingo.add(const Duration(days: 6)));

  Tot mes(int ano, int mes) => somaEntre(DateTime.utc(ano, mes, 1), DateTime.utc(ano, mes, diasNoMes(ano, mes)));

  /// Semanas (domingo) que tocam o mês.
  List<DateTime> semanasDoMes(int ano, int mes) {
    final out = <DateTime>[];
    for (var d = inicioSemana(DateTime.utc(ano, mes, 1)); !d.isAfter(DateTime.utc(ano, mes, diasNoMes(ano, mes))); d = d.add(const Duration(days: 7))) {
      out.add(d);
    }
    return out;
  }

  /// Média por semana dentro do mês: total do mês ÷ semanas do mês que tiveram venda (só os dias do mês contam).
  double? mediaSemanaNoMes(int ano, int mes) {
    var semanas = 0;
    var total = 0.0;
    final ini = DateTime.utc(ano, mes, 1), fim = DateTime.utc(ano, mes, diasNoMes(ano, mes));
    for (final s in semanasDoMes(ano, mes)) {
      final de = s.isBefore(ini) ? ini : s;
      final ate = s.add(const Duration(days: 6)).isAfter(fim) ? fim : s.add(const Duration(days: 6));
      final t = somaEntre(de, ate);
      if (t.n > 0) semanas++;
      total += t.total;
    }
    return semanas > 0 ? total / semanas : null;
  }

  Tot ano(int a) {
    final t = Tot();
    for (final e in dias.entries) {
      if (e.key.startsWith('$a-')) t.somar(e.value.n, e.value.total);
    }
    return t;
  }

  /// Média por mês no ano: total do ano ÷ meses com venda.
  double? mediaMesNoAno(int a) {
    var meses = 0;
    for (var m = 1; m <= 12; m++) {
      if (mes(a, m).n > 0) meses++;
    }
    return meses > 0 ? ano(a).total / meses : null;
  }

  /// Total geral: todas as vendas ativas desde o início.
  Tot get geral {
    final t = Tot();
    for (final x in dias.values) {
      t.somar(x.n, x.total);
    }
    return t;
  }

  String? get primeiroDia => dias.isEmpty ? null : (dias.keys.toList()..sort()).first;

  List<int> get anos => (dias.keys.map((d) => int.parse(d.substring(0, 4))).toSet().toList()..sort());
}
