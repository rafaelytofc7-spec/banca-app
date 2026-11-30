import 'dart:async';
import 'dart:convert';

/// Contas da calculadora em ponto fixo (sem erro de float): valores em BigInt com 6 casas.
/// O resultado mostrado é arredondado para centavos (meio para cima, longe do zero).
const _escala = 1000000;
final _e6 = BigInt.from(_escala);

class Fixo {
  const Fixo(this.v);
  final BigInt v; // valor * 1.000.000
  static Fixo zero = Fixo(BigInt.zero);

  /// "12,5" / "12.5" / "1.234,56" → Fixo. null se não for número.
  static Fixo? ler(String s) {
    var t = s.trim().replaceAll(' ', '');
    if (t.isEmpty) return null;
    if (t.contains(',')) t = t.replaceAll('.', '').replaceAll(',', '.');
    final m = RegExp(r'^(-?)(\d*)(?:\.(\d*))?$').firstMatch(t);
    if (m == null || ((m[2] ?? '').isEmpty && (m[3] ?? '').isEmpty)) return null;
    final inteiro = BigInt.parse((m[2] ?? '').isEmpty ? '0' : m[2]!);
    var frac = (m[3] ?? '');
    if (frac.length > 6) frac = frac.substring(0, 6);
    final f = BigInt.parse(frac.padRight(6, '0'));
    final v = inteiro * _e6 + f;
    return Fixo(m[1] == '-' ? -v : v);
  }

  static Fixo deCentavos(int c) => Fixo(BigInt.from(c) * BigInt.from(_escala ~/ 100));

  Fixo operator +(Fixo o) => Fixo(v + o.v);
  Fixo operator -(Fixo o) => Fixo(v - o.v);
  Fixo operator *(Fixo o) => Fixo(_divArred(v * o.v, _e6));
  Fixo? dividir(Fixo o) => o.v == BigInt.zero ? null : Fixo(_divArred(v * _e6, o.v));
  Fixo porcento() => Fixo(_divArred(v, BigInt.from(100)));

  /// Arredonda para centavos (0,005 → 0,01; -0,005 → -0,01).
  int get centavos => _divArred(v, BigInt.from(_escala ~/ 100)).toInt();
}

BigInt _divArred(BigInt a, BigInt b) {
  final neg = (a.isNegative) != (b.isNegative);
  final aa = a.abs(), bb = b.abs();
  final q = (aa * BigInt.two + bb) ~/ (bb * BigInt.two);
  return neg ? -q : q;
}

/// Centavos → "R$ 1.234,56" (ou "-R$ 1,00").
String brlC(int c) {
  final neg = c < 0;
  final a = c.abs();
  final reais = (a ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < reais.length; i++) {
    if (i > 0 && (reais.length - i) % 3 == 0) buf.write('.');
    buf.write(reais[i]);
  }
  return '${neg ? '-' : ''}R\$ $buf,${(a % 100).toString().padLeft(2, '0')}';
}

/// Número digitado para mostrar: "1234,5" → "1.234,5".
String numBr(String s) {
  final neg = s.startsWith('-');
  final t = neg ? s.substring(1) : s;
  final i = t.indexOf(',');
  final inteiro = i < 0 ? t : t.substring(0, i);
  final resto = i < 0 ? '' : t.substring(i);
  final buf = StringBuffer();
  for (var k = 0; k < inteiro.length; k++) {
    if (k > 0 && (inteiro.length - k) % 3 == 0) buf.write('.');
    buf.write(inteiro[k]);
  }
  return '${neg ? '-' : ''}$buf$resto';
}

const operadores = {'+', '−', '×', '÷'};

/// Expressão da calculadora (tokens: números com vírgula, "10%" ou operadores + − × ÷).
///
/// [centavos] = modo caixa registradora: os dígitos entram pelos centavos
/// (1, 2, 5 → 1,25; 5, 0, 0 → 5,00). Exceção: o número logo depois de × ou ÷ é uma
/// QUANTIDADE (3,50 × 2 = 7,00; 10,00 ÷ 4 = 2,50) e aceita vírgula (× 1,5 kg).
class Expressao {
  Expressao({this.centavos = false});
  final bool centavos;
  final List<String> tokens = [];

  /// O número no fim (ou o próximo a ser digitado) entra pelos centavos?
  bool get _emCentavos {
    if (!centavos) return false;
    final n = tokens.length;
    final u = _ultimo;
    if (u == null || _ehOp(u)) return !(u == '×' || u == '÷');
    final antes = n >= 2 ? tokens[n - 2] : null;
    return !(antes == '×' || antes == '÷');
  }

  /// A vírgula só serve na quantidade depois de × ou ÷ (no modo centavos ela é automática).
  bool get aceitaVirgula => !_emCentavos;

  static String _fmtCent(int c) => '${c ~/ 100},${(c % 100).toString().padLeft(2, '0')}';
  static int _centDe(String t) => int.tryParse(t.replaceAll(',', '')) ?? 0;

  bool get vazia => tokens.isEmpty;
  bool _ehOp(String t) => operadores.contains(t);
  String? get _ultimo => tokens.isEmpty ? null : tokens.last;

  void digito(String d) {
    if (_emCentavos) {
      if (d == ',') return; // no modo centavos a vírgula é automática
      final u = _ultimo;
      if (u != null && u.endsWith('%')) return;
      final novoNumero = u == null || _ehOp(u) || u.startsWith('-');
      if (u != null && u.startsWith('-')) tokens.removeLast();
      final novo = novoNumero ? d : u.replaceAll(',', '') + d;
      final digitos = novo.replaceFirst(RegExp(r'^0+(?=\d)'), '');
      if (digitos.length > 11) return;
      final t = _fmtCent(int.parse(digitos));
      if (novoNumero) {
        tokens.add(t);
      } else {
        tokens[tokens.length - 1] = t;
      }
      return;
    }
    final u = _ultimo;
    if (u == null || _ehOp(u)) {
      tokens.add(d == ',' ? '0,' : d);
      return;
    }
    if (u.endsWith('%')) return;
    if (d == ',' && u.contains(',')) return;
    if (d != ',' && u.contains(',') && u.split(',').last.length >= 6) return;
    if (u == '0' && d != ',') {
      tokens[tokens.length - 1] = d;
      return;
    }
    if (u.replaceAll(',', '').length >= 12) return;
    tokens[tokens.length - 1] = u + d;
  }

  void operador(String op) {
    final u = _ultimo;
    if (u == null) return;
    if (_ehOp(u)) {
      tokens[tokens.length - 1] = op;
    } else {
      tokens.add(op);
    }
  }

  void porcento() {
    final u = _ultimo;
    if (u == null || _ehOp(u) || u.endsWith('%')) return;
    if (_emCentavos) {
      // digitou 1, 0 (aparece 0,10) e tocou % → 10%
      tokens[tokens.length - 1] = '${_centDe(u)}%';
      return;
    }
    tokens[tokens.length - 1] = '$u%';
  }

  void apagar() {
    final u = _ultimo;
    if (u == null) return;
    if (_emCentavos && !_ehOp(u) && !u.endsWith('%')) {
      final c = _centDe(u) ~/ 10;
      if (c == 0) {
        tokens.removeLast();
      } else {
        tokens[tokens.length - 1] = _fmtCent(c);
      }
      return;
    }
    if (_ehOp(u) || u.length <= 1 || u == '0,') {
      tokens.removeLast();
    } else {
      tokens[tokens.length - 1] = u.substring(0, u.length - 1);
    }
  }

  void limpar() => tokens.clear();

  /// Começa de novo com um valor (ex.: resultado anterior ou total da venda).
  void definir(int centavos) {
    tokens
      ..clear()
      ..add(this.centavos && centavos >= 0 ? _fmtCent(centavos) : centavosParaTexto(centavos));
  }

  /// Texto para mostrar: "12 + 3,5 × 2".
  String get texto => tokens.map((t) => _ehOp(t) ? t : (t.endsWith('%') ? '${numBr(t.substring(0, t.length - 1))}%' : numBr(t))).join(' ');

  /// Tem conta de verdade (pelo menos um operador ou %).
  bool get temConta => tokens.any((t) => _ehOp(t) || t.endsWith('%'));

  /// Resultado em centavos (ignora operador no fim). null = vazio ou divisão por zero.
  int? get resultado => avaliar(tokens)?.centavos;

  static Fixo? avaliar(List<String> tks) {
    final t = [...tks];
    while (t.isNotEmpty && operadores.contains(t.last)) {
      t.removeLast();
    }
    if (t.isEmpty) return null;
    // termos de soma: lista de (sinal, produto)
    Fixo total = Fixo.zero;
    Fixo? termo;
    var sinal = 1;
    String? opMul;
    for (var i = 0; i < t.length; i++) {
      final k = t[i];
      if (k == '+' || k == '−') {
        total = sinal > 0 ? total + termo! : total - termo!;
        termo = null;
        sinal = k == '+' ? 1 : -1;
        opMul = null;
        continue;
      }
      if (k == '×' || k == '÷') {
        opMul = k;
        continue;
      }
      final pct = k.endsWith('%');
      final lido = Fixo.ler(pct ? k.substring(0, k.length - 1) : k);
      if (lido == null) return null;
      var n = lido;
      if (pct) {
        // 50 + 10% = 55 ; 50 × 10% = 5 ; 10% sozinho = 0,10
        n = (termo == null && i > 0 && opMul == null) ? total * lido.porcento() : lido.porcento();
      }
      if (termo == null) {
        termo = n;
      } else if (opMul == '×') {
        termo = termo * n;
      } else if (opMul == '÷') {
        termo = termo.dividir(n);
        if (termo == null) return null;
      }
      opMul = null;
    }
    if (termo == null) return total;
    return sinal > 0 ? total + termo : total - termo;
  }
}

String centavosParaTexto(int c) {
  final neg = c < 0;
  final a = c.abs();
  final r = a % 100;
  final s = r == 0 ? '${a ~/ 100}' : '${a ~/ 100},${r.toString().padLeft(2, '0')}'.replaceFirst(RegExp(r'0$'), '');
  return neg ? '-$s' : s;
}

/// Troco: pago - total, em centavos (negativo = falta).
int trocoCentavos(int totalC, int pagoC) => pagoC - totalC;

/// Notas e moedas do Brasil (centavos). Moeda de 1 centavo não circula mais na prática.
const cedulasMoedas = [20000, 10000, 5000, 2000, 1000, 500, 200, 100, 50, 25, 10, 5];

/// Sugestão de como dar o troco: {valor: quantidade}; "resto" fica com o que não fecha em 5 centavos.
({Map<int, int> partes, int resto}) decomporTroco(int c) {
  final partes = <int, int>{};
  var r = c < 0 ? 0 : c;
  for (final v in cedulasMoedas) {
    final q = r ~/ v;
    if (q > 0) {
      partes[v] = q;
      r -= q * v;
    }
  }
  return (partes: partes, resto: r);
}

String nomeCedula(int v) => v >= 200 ? 'R\$ ${v ~/ 100}' : (v == 100 ? 'R\$ 1 (moeda)' : '$v¢');

// ---------------- histórico (só no aparelho, apaga sozinho em 10 min) ----------------

const validadeHistorico = Duration(minutes: 10);

class ItemHistorico {
  ItemHistorico({required this.id, required this.criado, required this.tipo, required this.texto, this.resultado, this.total, this.pago, this.troco});
  final String id;
  final DateTime criado;
  final String tipo; // 'conta' | 'troco'
  final String texto;
  final int? resultado, total, pago, troco;

  DateTime get expira => criado.add(validadeHistorico);

  Map<String, dynamic> toJson() => {'id': id, 'c': criado.millisecondsSinceEpoch, 't': tipo, 'x': texto, 'r': resultado, 'to': total, 'p': pago, 'tr': troco};
  static ItemHistorico de(Map j) => ItemHistorico(
        id: j['id'] as String,
        criado: DateTime.fromMillisecondsSinceEpoch(j['c'] as int),
        tipo: j['t'] as String,
        texto: j['x'] as String,
        resultado: j['r'] as int?,
        total: j['to'] as int?,
        pago: j['p'] as int?,
        troco: j['tr'] as int?,
      );
}

/// Histórico da calculadora. Fica só no aparelho (preferências locais), nunca vai para o servidor.
/// Cada item some 10 minutos depois de criado: por timer e também ao abrir/voltar ao app (pela hora gravada).
class HistoricoCalc {
  HistoricoCalc({required this.ler, required this.gravar, DateTime Function()? relogio}) : agora = relogio ?? DateTime.now;
  final Future<String?> Function() ler;
  final Future<void> Function(String? json) gravar;
  final DateTime Function() agora;
  final List<ItemHistorico> itens = []; // mais novo primeiro
  final _mudou = StreamController<void>.broadcast();
  Stream<void> get mudou => _mudou.stream;
  bool _carregado = false;
  int _seq = 0;

  Future<void> carregar() async {
    if (!_carregado) {
      _carregado = true;
      try {
        final s = await ler();
        if (s != null) {
          itens
            ..clear()
            ..addAll((jsonDecode(s) as List).map((e) => ItemHistorico.de(e as Map)));
        }
      } catch (_) {
        itens.clear();
      }
    }
    await purgar();
  }

  /// Apaga o que passou de 10 minutos. Devolve quantos saíram.
  Future<int> purgar() async {
    final t = agora();
    final antes = itens.length;
    itens.removeWhere((i) => !i.expira.isAfter(t));
    final saiu = antes - itens.length;
    if (saiu > 0) await _salvar();
    return saiu;
  }

  Future<void> adicionar({required String tipo, required String texto, int? resultado, int? total, int? pago, int? troco}) async {
    final t = agora();
    itens.insert(0, ItemHistorico(id: '${t.microsecondsSinceEpoch}-${_seq++}', criado: t, tipo: tipo, texto: texto, resultado: resultado, total: total, pago: pago, troco: troco));
    if (itens.length > 200) itens.removeRange(200, itens.length);
    await purgar();
    await _salvar();
  }

  Future<void> limpar() async {
    itens.clear();
    await _salvar();
  }

  /// Minutos (arredondados para cima) até apagar.
  int minutosRestantes(ItemHistorico i) {
    final s = i.expira.difference(agora()).inSeconds;
    return s <= 0 ? 0 : (s + 59) ~/ 60;
  }

  Future<void> _salvar() async {
    await gravar(itens.isEmpty ? null : jsonEncode([for (final i in itens) i.toJson()]));
    _mudou.add(null);
  }
}
