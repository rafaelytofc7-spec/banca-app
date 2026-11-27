import 'calc.dart';
import 'util.dart';

bool promoAtiva(Linha p, [DateTime? agora]) {
  final a = agora ?? DateTime.now();
  if (p['preco_promocional'] == null) return false;
  // tolera diferença pequena de relógio entre aparelho e servidor
  final ini = p['promo_inicia_em'] as String?;
  if (ini != null && DateTime.parse(ini).isAfter(a.add(const Duration(minutes: 2)))) return false;
  final fim = p['promo_expira_em'] as String?;
  if (fim != null && DateTime.parse(fim).isBefore(a)) return false;
  return true;
}

double precoVenda(Linha p) => promoAtiva(p) ? n0(p['preco_promocional']) : n0(p['preco']);

double? custoBase(Linha p, Linha? c) {
  if (c == null) return null;
  final medio = n(c['custo_medio']), ultimo = n(c['custo_ultimo']);
  return p['base_custo'] == 'ultimo' ? (ultimo ?? medio) : (medio ?? ultimo);
}

List<Linha> ativos(Map<String, Linha> produtos) {
  final l = produtos.values.where((p) => p['excluido'] != true && p['ativo'] != false).toList();
  l.sort((a, b) {
    final o = (n0(a['ordem'])).compareTo(n0(b['ordem']));
    return o != 0 ? o : semAcento(a['nome'] ?? '').compareTo(semAcento(b['nome'] ?? ''));
  });
  return l;
}

List<Linha> buscar(List<Linha> lista, Map<String, Linha> codigos, String termo) {
  final t = semAcento(termo.trim());
  if (t.isEmpty) return lista;
  final porCodigo = codigos.values.where((c) => (c['codigo'] as String).contains(t)).map((c) => c['produto_id']).toSet();
  return lista.where((p) => semAcento(p['nome'] ?? '').contains(t) || porCodigo.contains(p['id'])).toList();
}

class Achado {
  final Linha produto;
  final double? quantidade;
  final double? total;
  Achado(this.produto, {this.quantidade, this.total});
}

/// Acha produto pelo código; código de balança (2xxxxxx…) usa o prefixo de 7 dígitos + valor.
Achado? acharPorCodigo(String codigo, Map<String, Linha> produtos, Map<String, Linha> codigos, [String modoBalanca = 'preco']) {
  final cod = codigo.trim();
  final c = codigos[cod];
  if (c != null) {
    final p = produtos[c['produto_id']];
    if (p != null && p['excluido'] != true) return Achado(p);
  }
  final b = lerCodigoBalanca(cod);
  if (b != null) {
    final cb = codigos[b.prefixo];
    final p = cb == null ? null : produtos[cb['produto_id']];
    if (p != null && p['excluido'] != true) {
      final pv = precoVenda(p);
      if (modoBalanca == 'peso') {
        final q = b.valor / 1000;
        return Achado(p, quantidade: q, total: r2(q * pv));
      }
      final total = b.valor / 100;
      return Achado(p, quantidade: pv > 0 ? (total / pv * 1000).roundToDouble() / 1000 : 1, total: total);
    }
  }
  return null;
}

const _emoji = <(String, String)>[
  (r'tomate', '🍅'), (r'banana', '🍌'), (r'alface|couve|rucula|agriao|cheiro|salsa|coentro|espinafre|repolho', '🥬'), (r'batata', '🥔'),
  (r'cebola', '🧅'), (r'alho', '🧄'), (r'mamao|manga', '🥭'), (r'laranja|tangerina|mexerica|ponkan', '🍊'), (r'limao', '🍋'), (r'maca', '🍎'),
  (r'pera', '🍐'), (r'uva', '🍇'), (r'morango', '🍓'), (r'melancia', '🍉'), (r'melao', '🍈'), (r'abacaxi', '🍍'), (r'abacate', '🥑'), (r'coco', '🥥'),
  (r'cenoura', '🥕'), (r'milho', '🌽'), (r'pimenta|pimentao', '🫑'), (r'pepino|abobrinha|chuchu|quiabo|jilo|vagem', '🥒'),
  (r'ovo', '🥚'), (r'leite|iogurte', '🥛'), (r'queijo', '🧀'), (r'pao', '🍞'), (r'refri|suco|agua', '🥤'), (r'kiwi', '🥝'), (r'abobora|moranga', '🎃'),
  (r'mandioca|aipim|inhame|gengibre', '🍠'), (r'pessego|ameixa|nectarina', '🍑'), (r'cereja|acerola', '🍒'), (r'brocolis|couve-flor', '🥦'), (r'cogumelo', '🍄'),
];
String emoji(String nome) {
  final s = semAcento(nome);
  for (final (r, e) in _emoji) {
    if (RegExp(r).hasMatch(s)) return e;
  }
  return nome.trim().isEmpty ? '•' : nome.trim()[0].toUpperCase();
}

const unidades = <(String, String)>[
  ('kg', 'kg'), ('un', 'unidade'), ('bandeja', 'bandeja'), ('maco', 'maço'), ('duzia', 'dúzia'), ('pacote', 'pacote'), ('cartela', 'cartela'), ('litro', 'litro'), ('caixa', 'caixa'),
];
String nomeUnidade(String? u) => u == 'un' ? 'un' : u == 'maco' ? 'maço' : u == 'duzia' ? 'dúzia' : (u ?? 'un');
