import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Carrega as fontes de verdade (Outfit e Inter) para os testes de tela medirem o texto como no aparelho.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (familia, arq) in [('Outfit', 'assets/fonts/Outfit.ttf'), ('Inter', 'assets/fonts/Inter.ttf'), ('MaterialIcons', '/home/box/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')]) {
    final f = File(arq);
    if (!f.existsSync()) continue;
    final l = FontLoader(familia)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    await l.load();
  }
  await testMain();
}
