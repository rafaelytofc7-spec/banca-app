import 'package:banca/nucleo/contas.dart';
import 'package:flutter_test/flutter_test.dart';

int? conta(String s, {bool centavos = false}) {
  final e = Expressao(centavos: centavos);
  for (final ch in s.split('')) {
    if (ch == ' ') continue;
    if ('+−×÷'.contains(ch)) {
      e.operador(ch);
    } else if (ch == '%') {
      e.porcento();
    } else {
      e.digito(ch);
    }
  }
  return e.resultado;
}

void main() {
  group('Contas em centavos (sem erro de float)', () {
    test('0,1 + 0,2 = 0,30 (float daria 0,30000000000000004)', () {
      expect(conta('0,1+0,2'), 30);
      expect(brlC(conta('0,1+0,2')!), 'R\$ 0,30');
    });
    test('somas de preços de feira', () {
      expect(conta('8,99+3,49+2,99+12,49'), 2796);
      expect(conta('1,10+2,20+3,30'), 660);
      expect(conta('19,99×3'), 5997);
    });
    test('precedência: × e ÷ antes de + e −', () {
      expect(conta('2+3×4'), 1400);
      expect(conta('10−4÷2'), 800);
    });
    test('divisão arredonda meio centavo para cima', () {
      expect(conta('10÷3'), 333);
      expect(conta('2÷3'), 67);
      expect(conta('0,05÷2'), 3); // 0,025 → 0,03
      expect(conta('1÷8'), 13); // 0,125 → 0,13
    });
    test('divisão por zero dá erro (null)', () => expect(conta('5÷0'), isNull));
    test('porcentagem', () {
      expect(conta('50+10%'), 5500);
      expect(conta('80−25%'), 6000);
      expect(conta('200×15%'), 3000);
      expect(conta('10%'), 10);
    });
    test('operador no fim é ignorado; operador repetido troca', () {
      expect(conta('12+'), 1200);
      final e = Expressao()
        ..digito('5')
        ..operador('+')
        ..operador('×')
        ..digito('3');
      expect(e.texto, '5 × 3');
      expect(e.resultado, 1500);
    });
    test('vírgula, apagar e milhar', () {
      final e = Expressao();
      for (final d in ['1', '2', '3', '4', ',', '5']) {
        e.digito(d);
      }
      expect(e.texto, '1.234,5');
      e.apagar();
      e.apagar();
      expect(e.texto, '1.234');
      expect(brlC(e.resultado!), 'R\$ 1.234,00');
      e.digito(',');
      e.digito(',');
      expect(e.tokens.last, '1234,');
    });
    test('definir com total da venda (centavos)', () {
      final e = Expressao()..definir(2790);
      expect(e.texto, '27,9');
      expect(e.resultado, 2790);
      e.operador('+');
      e.digito('1');
      expect(e.resultado, 2890);
    });
  });

  group('Troco', () {
    test('troco e falta', () {
      expect(trocoCentavos(2796, 5000), 2204);
      expect(trocoCentavos(2796, 2796), 0);
      expect(trocoCentavos(2796, 2000), -796);
    });
    test('valores que quebram float: 100 − 99,99 e 0,30 − 0,10', () {
      expect(trocoCentavos(conta('99,99')!, 10000), 1);
      expect(trocoCentavos(conta('0,1+0,2')!, conta('0,4')!), 10);
    });
    test('sugestão de notas/moedas', () {
      expect(decomporTroco(2204).partes, {2000: 1, 200: 1});
      expect(decomporTroco(2204).resto, 4);
      expect(decomporTroco(8765).partes, {5000: 1, 2000: 1, 1000: 1, 500: 1, 200: 1, 50: 1, 10: 1, 5: 1});
      expect(decomporTroco(8765).resto, 0);
      expect(decomporTroco(3).resto, 3);
      expect(decomporTroco(-5).partes, isEmpty);
    });
    test('brlC', () {
      expect(brlC(123456789), 'R\$ 1.234.567,89');
      expect(brlC(-5), '-R\$ 0,05');
      expect(brlC(0), 'R\$ 0,00');
    });
  });

  group('Histórico (apaga em 10 minutos)', () {
    late DateTime agora;
    String? disco;
    HistoricoCalc novo() => HistoricoCalc(ler: () async => disco, gravar: (s) async => disco = s, relogio: () => agora);

    setUp(() {
      agora = DateTime(2026, 11, 27, 19, 0);
      disco = null;
    });

    test('item some exatamente aos 10 minutos; contagem em minutos', () async {
      final h = novo();
      await h.carregar();
      await h.adicionar(tipo: 'conta', texto: '2 + 2 =', resultado: 400);
      agora = agora.add(const Duration(minutes: 3));
      await h.adicionar(tipo: 'troco', texto: 'Venda', total: 2796, pago: 5000, troco: 2204);
      expect(h.itens.length, 2);
      expect(h.itens.first.tipo, 'troco', reason: 'mais novo primeiro');
      expect(h.minutosRestantes(h.itens.last), 7);
      agora = agora.add(const Duration(minutes: 6, seconds: 59));
      expect(await h.purgar(), 0);
      expect(h.minutosRestantes(h.itens.last), 1);
      agora = agora.add(const Duration(seconds: 1)); // 10:00 do primeiro
      expect(await h.purgar(), 1);
      expect(h.itens.single.tipo, 'troco');
      agora = agora.add(const Duration(minutes: 3));
      await h.purgar();
      expect(h.itens, isEmpty);
      expect(disco, isNull, reason: 'nada guardado quando vazio');
    });

    test('sobrevive a fechar e abrir o app, e ao abrir apaga o que venceu', () async {
      final h = novo();
      await h.carregar();
      await h.adicionar(tipo: 'conta', texto: '1 + 1 =', resultado: 200);
      agora = agora.add(const Duration(minutes: 8));
      await h.adicionar(tipo: 'conta', texto: '3 × 3 =', resultado: 900);
      final h2 = novo();
      await h2.carregar();
      expect(h2.itens.length, 2);
      agora = agora.add(const Duration(minutes: 5)); // app ficou fechado
      final h3 = novo();
      await h3.carregar();
      expect(h3.itens.single.texto, '3 × 3 =');
    });

    test('limpar manual', () async {
      final h = novo();
      await h.carregar();
      await h.adicionar(tipo: 'conta', texto: 'x', resultado: 1);
      await h.limpar();
      expect(h.itens, isEmpty);
      expect(disco, isNull);
    });

    test('dado corrompido não quebra', () async {
      disco = '{lixo';
      final h = novo();
      await h.carregar();
      expect(h.itens, isEmpty);
    });
  });

  group('Modo centavos (caixa registradora): dígitos entram pelos centavos', () {
    int? c(String s) => conta(s, centavos: true);
    Expressao digitar(String s) {
      final e = Expressao(centavos: true);
      for (final ch in s.split('')) {
        if (ch == ' ') continue;
        if ('+−×÷'.contains(ch)) {
          e.operador(ch);
        } else if (ch == '%') {
          e.porcento();
        } else if (ch == '<') {
          e.apagar();
        } else {
          e.digito(ch);
        }
      }
      return e;
    }

    test('1, 2, 5 → 1,25; 5, 0, 0 → 5,00; 1 → 0,01', () {
      expect(digitar('125').texto, '1,25');
      expect(digitar('125').resultado, 125);
      expect(digitar('500').texto, '5,00');
      expect(digitar('500').resultado, 500);
      expect(digitar('1').texto, '0,01');
      expect(digitar('0').texto, '0,00');
      expect(digitar('05').texto, '0,05');
      expect(digitar('123456').texto, '1.234,56');
    });
    test('apagar tira o último dígito', () {
      expect(digitar('125<').texto, '0,12');
      expect(digitar('125<<').texto, '0,01');
      expect(digitar('125<<<').vazia, isTrue);
      expect(digitar('5,4,9').texto, '5,49', reason: 'vírgula não faz nada no modo centavos');
    });
    test('valores certos ao registrar (nada de 100×)', () {
      expect(c('1250'), 1250); // R\$ 12,50
      expect(c('549+1200'), 1749);
      expect(c('10+20'), 30); // 0,10 + 0,20 = 0,30
      expect(c('999−1'), 998);
    });
    test('× e ÷: o número depois é quantidade (aceita vírgula)', () {
      expect(c('350×2'), 700);
      expect(digitar('350×2').texto, '3,50 × 2');
      expect(c('1000÷4'), 250);
      expect(c('899×1,5'), 1349); // 13,485 → 13,49
      expect(c('549+350×2+100'), 1349);
      expect(digitar('350×2+1').texto, '3,50 × 2 + 0,01');
    });
    test('% vira porcentagem inteira (1, 0, % → 10%)', () {
      expect(digitar('5000+10%').texto, '50,00 + 10%');
      expect(c('5000+10%'), 5500);
      expect(c('8000−25%'), 6000);
    });
    test('definir (resultado / total da venda) fica com 2 casas e continua a conta', () {
      final e = Expressao(centavos: true)..definir(2790);
      expect(e.texto, '27,90');
      e.operador('+');
      e.digito('1');
      expect(e.resultado, 2791);
    });
    test('limite de dígitos', () {
      expect(digitar('123456789012345').tokens.last.replaceAll(',', '').length, 11);
    });
  });
}
