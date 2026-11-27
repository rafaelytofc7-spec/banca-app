import 'package:flutter/foundation.dart';

/// Configuração de build (--dart-define-from-file=config/loja.json). Nada de segredo aqui:
/// o nome da loja e a chave publicável vêm só do build.
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://zmsertdphnhaontkojqa.supabase.co');
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY');
  static const loja = String.fromEnvironment('BANCA_LOJA', defaultValue: 'ensaio');
  static const nomeLoja = String.fromEnvironment('BANCA_NOME_LOJA', defaultValue: 'Minha loja');
  static const versaoCode = 40001;
  static const versaoNome = '1.0.0-teste.1';
  /// Só para testes automáticos: o navegador se passa por celular (entra sozinho como Caixa).
  static const fingirAndroid = bool.fromEnvironment('BANCA_E2E_ANDROID');
  static const e2e = bool.fromEnvironment('BANCA_E2E');

  static bool get ehTeste => loja != 'principal';

  /// Plataforma informada ao servidor ('android' entra sozinho como Caixa nas lojas que permitem).
  static String get plataforma {
    if (kIsWeb) return (e2e && fingirAndroid) ? 'android' : 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.windows:
        return 'windows';
      default:
        return 'web';
    }
  }

  /// Linha própria do Banca na tabela de versões (atualização obrigatória).
  static String get chaveVersao => 'banca-${plataforma == 'android' && kIsWeb ? 'web' : plataforma}';
}
