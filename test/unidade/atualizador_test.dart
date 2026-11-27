import 'package:banca/nucleo/atualizador.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final linha = {
    'atual': 40300,
    'url': 'https://x/Banca-1.2.0.apk',
    'arquivos': {
      'pagina': 'https://x/releases/tag/v1.2.0',
      'universal': {'url': 'https://x/Banca-1.2.0.apk', 'sha256': 'u'},
      'arm64-v8a': {'url': 'https://x/Banca-1.2.0-arm64-v8a.apk', 'sha256': 'a'},
      'armeabi-v7a': {'url': 'https://x/Banca-1.2.0-armeabi-v7a.apk', 'sha256': 'b'},
    },
  };

  test('Escolhe o APK do processador do aparelho, com SHA-256', () {
    expect(escolherArquivo(linha, 'arm64-v8a'), {'url': 'https://x/Banca-1.2.0-arm64-v8a.apk', 'sha256': 'a', 'abi': 'arm64-v8a'});
    expect(escolherArquivo(linha, 'armeabi-v7a')['sha256'], 'b');
  });

  test('Processador sem APK próprio ou sem lista: usa o universal / o link antigo', () {
    expect(escolherArquivo(linha, 'x86')['url'], 'https://x/Banca-1.2.0.apk');
    expect(escolherArquivo(linha, null)['abi'], 'universal');
    expect(escolherArquivo({'url': 'https://y/a.apk'}, 'arm64-v8a'), {'url': 'https://y/a.apk', 'sha256': null, 'abi': 'universal'});
    expect(escolherArquivo(null, 'arm64-v8a')['url'], isNull);
  });

  test('Link de reserva: página da versão, senão o link do APK', () {
    expect(paginaDaVersao(linha), 'https://x/releases/tag/v1.2.0');
    expect(paginaDaVersao({'url': 'https://y/a.apk'}), 'https://y/a.apk');
  });
}
