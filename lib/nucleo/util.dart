import 'dart:math';
import 'package:intl/intl.dart';

typedef Linha = Map<String, dynamic>;

final _rnd = Random.secure();
String novoId() {
  final b = List<int>.generate(16, (_) => _rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

double? n(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

double n0(dynamic v) => n(v) ?? 0;

double r2(double v) => (v * 100).roundToDouble() / 100;

final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);
String brl(num? v) => v == null || !v.isFinite ? '—' : _brl.format(v).replaceAll('\u00a0', ' ');

String numero(num? v, [int casas = 3]) {
  if (v == null || !v.isFinite) return '—';
  final f = NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: casas);
  var s = f.format(v);
  if (s.contains(',')) s = s.replaceFirst(RegExp(r',?0+$'), '');
  return s;
}

String pct(num? v) => v == null || !v.isFinite ? '—' : '${((v * 10).round() / 10).toString().replaceAll('.', ',')}%';

/// "1.234,56" | "1234.56" | "12,5" → número. Vazio → null.
double? lerNumero(String? txt) {
  if (txt == null) return null;
  var s = txt.trim().replaceAll(RegExp(r'\s|R\$|%|kg', caseSensitive: false), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) s = s.replaceAll('.', '').replaceFirst(',', '.');
  return double.tryParse(s);
}

/// Horário de Brasília (UTC−3, sem horário de verão desde 2019).
DateTime emSP(DateTime d) => d.toUtc().subtract(const Duration(hours: 3));
DateTime lerData(String iso) => DateTime.parse(iso);
String diaSP([Object? d]) {
  final dt = d == null ? DateTime.now() : (d is String ? DateTime.parse(d) : d as DateTime);
  final s = emSP(dt);
  return '${s.year.toString().padLeft(4, '0')}-${s.month.toString().padLeft(2, '0')}-${s.day.toString().padLeft(2, '0')}';
}
String horaSP(String iso) {
  final s = emSP(DateTime.parse(iso));
  return '${s.hour.toString().padLeft(2, '0')}:${s.minute.toString().padLeft(2, '0')}';
}
String dataCurta(String dia) {
  final p = dia.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}' : dia;
}
String agoraIso() => DateTime.now().toUtc().toIso8601String();

String semAcento(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i >= 0 ? para[i] : c);
  }
  return b.toString();
}

String haQuanto(String? iso) {
  if (iso == null) return 'nunca';
  final s = DateTime.now().difference(DateTime.parse(iso)).inSeconds;
  if (s < 60) return 'agora';
  if (s < 3600) return 'há ${s ~/ 60} min';
  if (s < 86400) return 'há ${s ~/ 3600} h';
  return 'há ${s ~/ 86400} d';
}
