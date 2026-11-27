import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nucleo/banco.dart';
import 'nucleo/config.dart';
import 'nucleo/loja.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseKey);
  final db = Banco(driftDatabase(
    name: 'banca_${Config.loja}',
    web: DriftWebOptions(sqlite3Wasm: Uri.parse('sqlite3.wasm'), driftWorker: Uri.parse('drift_worker.js')),
  ));
  final loja = Loja(db: db, cliente: Supabase.instance.client);
  // internet some/volta
  Connectivity().onConnectivityChanged.listen((r) => loja.definirOnline(!r.contains(ConnectivityResult.none)));
  // voltou para o app: reconecta e envia a fila
  AppLifecycleListener(onResume: () {
    unawaited(loja.reconectar());
    unawaited(loja.historicoCalc.purgar());
  });
  runApp(BancaApp(loja: loja));
  unawaited(loja.iniciar());
}
