import 'dart:convert';
import 'package:banca/nucleo/calc.dart';
import 'package:banca/nucleo/loja.dart';
import 'package:banca/nucleo/util.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('arredonda para ,49 / ,99', () {
    expect(arredondar(5.10), 5.49);
    expect(arredondar(5.49), 5.49);
    expect(arredondar(5.50), 5.99);
    expect(arredondar(0.10), 0.49);
    expect(arredondar(7.23, 'x9'), 7.29);
    expect(arredondar(7.234, 'nenhum'), 7.23);
  });
  test('preço sugerido com margem padrão de 35% sobre a venda', () {
    expect(margemPadrao, 35);
    // 3,70 / 0,65 = 5,69 → 5,99
    expect(precoSugerido(3.70, 35), 5.99);
    expect(precoSugerido(null, 35), isNull);
    expect(precoSugerido(2, 50, '49_99', 'markup'), 3.49);
    expect(margemDe(10, 6.5)!.round(), 35);
  });
  test('custo efetivo considera perda e custo médio pondera estoque', () {
    expect(custoEfetivo(20, 10, 10), closeTo(2.2222, 0.001));
    expect(custoMedioNovo(10, 2, 10, 3), 2.5);
  });
  test('código de balança (preço embutido)', () {
    final r = lerCodigoBalanca('2001230012345');
    expect(r, isNotNull);
  });
  test('manifesto do dia igual ao do servidor (n, soma, hash dos ids)', () {
    final vs = [
      {'id': 'b', 'total': 2.5, 'criado_em': '2026-11-27T15:00:00Z', 'excluido': false},
      {'id': 'a', 'total': 10, 'criado_em': '2026-11-27T13:00:00Z', 'excluido': false},
      {'id': 'c', 'total': 99, 'criado_em': '2026-11-27T14:00:00Z', 'excluido': true},
      {'id': 'd', 'total': 1, 'criado_em': '2026-11-28T02:30:00Z', 'excluido': false}, // 23:30 em SP → dia 27
    ];
    final m = Loja.manifestoLocal(vs);
    expect(m.keys, ['2026-11-27']);
    expect(m['2026-11-27']!['n'], 3);
    expect(m['2026-11-27']!['soma'], 13.5);
    expect(m['2026-11-27']!['hash'], sha256.convert(utf8.encode('a,b,c:x,d')).toString());
    expect(Loja.manifestosIguais(m['2026-11-27'], {'n': 3, 'soma': '13.50', 'hash': m['2026-11-27']!['hash']}), isTrue);
  });
  test('dia em São Paulo (UTC-3)', () {
    expect(diaSP('2026-11-28T02:59:00Z'), '2026-11-27');
    expect(diaSP('2026-11-28T03:00:00Z'), '2026-11-28');
  });
}
