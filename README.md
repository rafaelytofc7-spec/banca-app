# Banca

**Vendas, estoque e caixa — offline primeiro.** App em Flutter (Android, Windows e web) para uma loja pequena:
caixa com leitor de código de barras, venda rápida com calculadora (+ − × ÷) e troco na própria tela, chegada de mercadoria com custo efetivo,
calculadora de preço (margem padrão 35%, arredondamento ,49/,99), fornecedores com histórico diário de custo,
sugestões de promoção, encomendas, contagem inicial de estoque, relatório diário, calendário de vendas (dia, semana, mês, ano, médias e soma total), calculadora com troco (histórico local que apaga em 10 min) e painel no computador.

- Funciona sem internet: tudo fica no aparelho (SQLite) e sobe sozinho quando a conexão volta.
- Tempo real entre aparelhos (Supabase Realtime).
- Vigia da sincronização: sinal de vida + manifesto por dia (quantidade, soma e hash das vendas). O que falta no servidor é reenviado da cópia do aparelho; o que falta no aparelho é baixado. Aviso de atraso e botão **Reenviar tudo**.
- Quem instala o APK entra como **Caixa** (nas lojas que permitem). **Admin** só por convite (QR de uso único) ou código de recuperação.
- Preço, fornecedores, promoções e contagem são só do Admin — protegido no servidor (RLS + funções), não só na tela.
- Atualização obrigatória pela tabela de versões (`banca-android`, `banca-web`, `banca-windows`): cada publicação força a versão nova.
  No Android o app baixa o APK do próprio processador (com conferência SHA-256) e abre o instalador; na web a página recarrega sozinha.
  Antes de travar, a fila do aparelho termina de subir (nenhuma venda se perde).

## Baixar

- Android: [Releases](https://github.com/rafaelytofc7-spec/banca-app/releases/latest)
  - `Banca-1.4.1-arm64-v8a.apk` (~30 MB, quase todo celular de 2017 para cá)
  - `Banca-1.4.1-armeabi-v7a.apk` (~26 MB, celulares antigos/32 bits)
  - `Banca-1.4.1.apk` (~82 MB, universal — serve em qualquer um)
- Painel no PC (navegador): https://rafaelytofc7-spec.github.io/banca-app/ (entra com convite QR ou código de recuperação de Admin)
- Versão de teste (loja de ensaio): https://rafaelytofc7-spec.github.io/banca-app/teste/
- Windows (.exe): o build automático está em [`ci/windows.yml`](ci/windows.yml). Para ativar, mova para `.github/workflows/` (precisa da permissão `workflow`) e cadastre os segredos `SUPABASE_KEY`, `BANCA_LOJA` e `BANCA_NOME_LOJA`.

## Build

O nome da loja e a chave publicável **não ficam no código**: vêm de um arquivo de build fora do git.

```bash
cp config/loja.exemplo.json config/loja.json   # preencha (o arquivo é ignorado pelo git)
flutter build apk --release --dart-define-from-file=config/loja.json
flutter build web --release --dart-define-from-file=config/loja-web.local.json --base-href /banca-app/   # sem o nome da loja
flutter build windows --release --dart-define-from-file=config/loja.json
```

Publicar (build, release, painel web e **forçar** a versão nova em todo mundo): `scripts/publicar.sh`
(confere assinatura, pacote, versionCode e o SHA-256 do download antes de forçar; `FORCAR=0` publica sem forçar).

A assinatura do APK usa um arquivo `key.properties` fora do repositório (`BANCA_KEYSTORE_PROPS=/caminho/key.properties`).

## Testes

```bash
flutter test test/unidade          # cálculos, manifesto, telas
flutter test test/integracao       # ponta a ponta numa loja de teste (precisa de sessões/códigos fora do repo)
```

## Backend

Usa o backend Supabase "v3" (tabelas `v3_*`, funções `security definer`, RLS só leitura, pg_cron para relatório diário e promoções).
