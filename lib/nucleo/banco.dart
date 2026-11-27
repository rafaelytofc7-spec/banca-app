import 'dart:convert';
import 'package:drift/drift.dart';
import 'util.dart';

/// Banco local (SQLite via drift). Guarda a cópia dos dados da loja, a fila de envio,
/// o diário de vendas deste aparelho (40 dias) e preferências. Sem geração de código:
/// tudo em SQL simples, com JSON por linha.
class Banco extends GeneratedDatabase {
  Banco(super.executor);

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];
  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  int get schemaVersion => 1;

  static const _ddl = [
    'create table if not exists linhas (tabela text not null, chave text not null, json text not null, primary key (tabela, chave))',
    'create table if not exists fila (id text primary key, ordem integer not null, json text not null)',
    'create table if not exists diario (id text primary key, criado_em text not null, json text not null)',
    'create table if not exists prefs (chave text primary key, valor text not null)',
  ];

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          for (final s in _ddl) {
            await customStatement(s);
          }
        },
        beforeOpen: (d) async {
          for (final s in _ddl) {
            await customStatement(s);
          }
        },
      );

  Future<Map<String, Map<String, Linha>>> lerLinhas() async {
    final out = <String, Map<String, Linha>>{};
    final rs = await customSelect('select tabela, chave, json from linhas').get();
    for (final r in rs) {
      (out[r.read<String>('tabela')] ??= {})[r.read<String>('chave')] = jsonDecode(r.read<String>('json')) as Linha;
    }
    return out;
  }

  /// Grava (ou apaga, quando o valor é null) as linhas que mudaram.
  Future<void> gravarLinhas(Map<String, Map<String, Linha?>> mudou) async {
    if (mudou.isEmpty) return;
    await transaction(() async {
      for (final t in mudou.entries) {
        for (final e in t.value.entries) {
          if (e.value == null) {
            await customStatement('delete from linhas where tabela = ? and chave = ?', [t.key, e.key]);
          } else {
            await customStatement('insert or replace into linhas (tabela, chave, json) values (?, ?, ?)', [t.key, e.key, jsonEncode(e.value)]);
          }
        }
      }
    });
  }

  Future<void> apagarTabela(String tabela) => customStatement('delete from linhas where tabela = ?', [tabela]);

  Future<List<Linha>> lerFila() async {
    final rs = await customSelect('select json from fila order by ordem').get();
    return rs.map((r) => jsonDecode(r.read<String>('json')) as Linha).toList();
  }

  /// A fila é gravada inteira e na hora (é pequena e não pode se perder).
  Future<void> gravarFila(List<Linha> fila) async {
    await transaction(() async {
      await customStatement('delete from fila');
      var i = 0;
      for (final op in fila) {
        await customStatement('insert into fila (id, ordem, json) values (?, ?, ?)', [op['id'], i++, jsonEncode(op)]);
      }
    });
  }

  Future<Map<String, Linha>> lerDiario() async {
    final rs = await customSelect('select id, json from diario').get();
    return {for (final r in rs) r.read<String>('id'): jsonDecode(r.read<String>('json')) as Linha};
  }

  Future<void> gravarDiario(String id, Linha? j) async {
    if (j == null) {
      await customStatement('delete from diario where id = ?', [id]);
    } else {
      await customStatement('insert or replace into diario (id, criado_em, json) values (?, ?, ?)', [id, j['criado_em'], jsonEncode(j)]);
    }
  }

  Future<void> limparDiario(String antesDe) => customStatement('delete from diario where criado_em < ?', [antesDe]);

  Future<String?> pref(String chave) async {
    final r = await customSelect('select valor from prefs where chave = ?', variables: [Variable.withString(chave)]).getSingleOrNull();
    return r?.read<String>('valor');
  }

  Future<void> definirPref(String chave, String? valor) => valor == null
      ? customStatement('delete from prefs where chave = ?', [chave])
      : customStatement('insert or replace into prefs (chave, valor) values (?, ?)', [chave, valor]);
}
