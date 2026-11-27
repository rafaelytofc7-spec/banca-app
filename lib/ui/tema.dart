import 'package:material_ui/material_ui.dart';

/// Identidade visual do Banca (aprovada): berinjela, tangerina, lima, tinta e fundo lilás claro.
class Cores {
  static const berinjela = Color(0xFF3F2A78);
  static const berinjela2 = Color(0xFF5B43A8);
  static const tangerina = Color(0xFFFF7A45);
  static const lima = Color(0xFFB8E04A);
  static const tinta = Color(0xFF1C1530);
  static const fundo = Color(0xFFFAF7FF);
  static const fundo2 = Color(0xFFF0EAFB);
  static const fundo3 = Color(0xFFE4DBF7);
  static const sub = Color(0xFF6B6283);
  static const ok = Color(0xFF2E9E5B);
  static const alerta = Color(0xFFE8A317);
  static const erro = Color(0xFFD64545);
}

const fonteTitulo = 'Outfit';
const fonteTexto = 'Inter';

TextStyle titulo(double tam, {FontWeight peso = FontWeight.w700, Color? cor}) =>
    TextStyle(fontFamily: fonteTitulo, fontSize: tam, fontWeight: peso, color: cor, letterSpacing: -0.2);

ThemeData temaBanca() {
  final esquema = ColorScheme.fromSeed(
    seedColor: Cores.berinjela,
    primary: Cores.berinjela,
    onPrimary: Colors.white,
    secondary: Cores.tangerina,
    onSecondary: Colors.white,
    tertiary: Cores.lima,
    onTertiary: Cores.tinta,
    surface: Cores.fundo,
    onSurface: Cores.tinta,
    error: Cores.erro,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: esquema, fontFamily: fonteTexto, scaffoldBackgroundColor: Cores.fundo);
  final raio = BorderRadius.circular(16);
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      displayLarge: titulo(44, peso: FontWeight.w800),
      headlineMedium: titulo(28),
      headlineSmall: titulo(22),
      titleLarge: titulo(20),
      titleMedium: titulo(16, peso: FontWeight.w600),
    ),
    appBarTheme: const AppBarTheme(backgroundColor: Cores.berinjela, foregroundColor: Colors.white, elevation: 0),
    cardTheme: CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: raio),
        textStyle: titulo(16, peso: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: raio),
        side: const BorderSide(color: Cores.fundo3, width: 1.5),
        textStyle: titulo(15, peso: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: raio, borderSide: const BorderSide(color: Cores.fundo3)),
      enabledBorder: OutlineInputBorder(borderRadius: raio, borderSide: const BorderSide(color: Cores.fundo3)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    chipTheme: base.chipTheme.copyWith(shape: const StadiumBorder(), side: const BorderSide(color: Cores.fundo3)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Cores.fundo3,
      labelTextStyle: WidgetStatePropertyAll(titulo(12, peso: FontWeight.w600)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Cores.tinta),
  );
}
