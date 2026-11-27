import 'util.dart';

/// Custo por unidade útil da compra: (valor + frete) ÷ (quantidade × (1 − perda)).
double? custoEfetivo(double valorPago, double quantidade, [double perdaPct = 0, double frete = 0]) {
  if (!(quantidade > 0) || !(valorPago > 0)) return null;
  final util = quantidade * (1 - perdaPct / 100);
  if (!(util > 0)) return null;
  return (valorPago + frete) / util;
}

/// Custo médio ponderado depois de uma entrada. Estoque negativo conta como zero.
double? custoMedioNovo(double estoque, double? custoMedio, double qtdUtil, double? custoNovo) {
  if (custoNovo == null) return custoMedio;
  final e = estoque < 0 ? 0.0 : estoque;
  if (custoMedio == null || e == 0) return custoNovo;
  return (e * custoMedio + qtdUtil * custoNovo) / (e + qtdUtil);
}

/// Arredonda para ,49 ou ,99 (padrão), para ,x9 ou não arredonda.
double arredondar(double v, [String modo = '49_99']) {
  if (!v.isFinite) return v;
  if (modo == 'nenhum') return r2(v);
  if (modo == 'x9') return r2((r2(v) * 10).ceilToDouble() / 10 - 0.01);
  final v2 = r2(v);
  final inteiro = v2.floorToDouble();
  final r = v2 <= inteiro + 0.49 + 1e-9 ? inteiro + 0.49 : inteiro + 0.99;
  return r2(r < 0.49 ? 0.49 : r);
}

/// Preço bruto para a margem desejada (% sobre a venda, ou markup %).
double precoParaMargem(double custo, double margemPct, [String modo = 'venda']) {
  if (modo == 'markup') return custo * (1 + margemPct / 100);
  final m = (margemPct > 95 ? 95 : margemPct) / 100;
  return custo / (1 - m);
}

double? precoSugerido(double? custo, double margemPct, [String arred = '49_99', String modo = 'venda']) {
  if (custo == null || !(custo > 0)) return null;
  return arredondar(precoParaMargem(custo, margemPct, modo), arred);
}

double? margemDe(double preco, double? custo, [String modo = 'venda']) {
  if (custo == null || !(preco > 0) || !(custo > 0)) return null;
  return modo == 'markup' ? (preco - custo) / custo * 100 : (preco - custo) / preco * 100;
}

/// Código de balança (EAN-13 começando com 2): 2 + PLU(5) + valor(5) + DV.
({String prefixo, int valor})? lerCodigoBalanca(String codigo) {
  if (!RegExp(r'^2\d{12}$').hasMatch(codigo)) return null;
  return (prefixo: codigo.substring(0, 7), valor: int.parse(codigo.substring(7, 12)));
}

const margemPadrao = 35.0;
