#!/usr/bin/env bash
# Publica uma versão nova do Banca e FORÇA todo mundo a atualizar.
#
#   scripts/publicar.sh                # build + release + painel web + mínima = nova versão
#   SEM_BUILD=1 scripts/publicar.sh    # reaproveita os APKs/web já gerados em $SAIDA
#   FORCAR=0 scripts/publicar.sh       # publica sem forçar (mínima não muda)
#
# Nada de segredo aqui: chave de assinatura, chave publicável e a chave de publicar
# ficam em arquivos FORA do repositório (veja as variáveis abaixo).
set -euo pipefail
cd "$(dirname "$0")/.."

SEGREDOS=${BANCA_SEGREDOS:-/home/box/.secrets}
export BANCA_KEYSTORE_PROPS=${BANCA_KEYSTORE_PROPS:-$SEGREDOS/banca/keystore.properties}
CFG_APK=${CFG_APK:-config/loja-principal.local.json}        # APK da loja real
CFG_WEB=${CFG_WEB:-config/loja-principal-web.local.json}    # painel web (sem o nome da loja)
CFG_WEB_TESTE=${CFG_WEB_TESTE:-config/loja-web.local.json}  # /teste/ (loja de ensaio)
PAGES=${PAGES:-/workspace/banca-pages}                      # clone do branch gh-pages
REPO=${REPO:-rafaelytofc7-spec/banca-app}
CERT=${CERT:-f853559d0aac34f28bf5d4408123f48987efeb5c822908e0c688d7674cf5e2bd}  # assinatura de TODAS as versões
PACOTE=app.banca.vendas
FORCAR=${FORCAR:-1}
BT=${BT:-$ANDROID_HOME/build-tools/36.0.0}
# shellcheck disable=SC1091
source "$SEGREDOS/banca/publicar.env"   # BANCA_PUBLICAR_CHAVE

VER=$(sed -nE 's/^version: *([^+]+)\+([0-9]+).*/\1/p' pubspec.yaml)
CODE=$(sed -nE 's/^version: *([^+]+)\+([0-9]+).*/\2/p' pubspec.yaml)
grep -q "versaoCode = $CODE;" lib/nucleo/config.dart || { echo "config.dart não está em $CODE"; exit 1; }
grep -q "versaoNome = '$VER';" lib/nucleo/config.dart || { echo "config.dart não está em $VER"; exit 1; }
TAG=v$VER
SAIDA=${SAIDA:-/workspace/banca-rel-$VER}
URLBASE=https://github.com/$REPO/releases/download/$TAG
SITE=https://${REPO%%/*}.github.io/${REPO##*/}/
SUPA_URL=$(jq -r .SUPABASE_URL "$CFG_APK")
SUPA_KEY=$(jq -r .SUPABASE_KEY "$CFG_APK")
mkdir -p "$SAIDA"
echo "== Banca $VER ($CODE) → $SAIDA"

if [ -z "${SEM_BUILD:-}" ]; then
  flutter build apk --release --dart-define-from-file="$CFG_APK"
  cp build/app/outputs/flutter-apk/app-release.apk "$SAIDA/Banca-$VER.apk"
  # por processador (menor); gradle.properties: force-version-code-ignoring-abi=true (mesmo versionCode)
  flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --dart-define-from-file="$CFG_APK"
  cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$SAIDA/Banca-$VER-arm64-v8a.apk"
  cp build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk "$SAIDA/Banca-$VER-armeabi-v7a.apk"
  flutter build web --release --dart-define-from-file="$CFG_WEB" --base-href /banca-app/ -o "$SAIDA/web"
  flutter build web --release --dart-define-from-file="$CFG_WEB_TESTE" --base-href /banca-app/teste/ -o "$SAIDA/web-teste"
fi

APKS=("Banca-$VER.apk" "Banca-$VER-arm64-v8a.apk" "Banca-$VER-armeabi-v7a.apk")
echo "== conferindo assinatura, pacote e versionCode (senão não instala por cima)"
for f in "${APKS[@]}"; do
  p="$SAIDA/$f"
  assin=$("$BT/apksigner" verify --print-certs "$p")
  grep -q "certificate SHA-256 digest: $CERT" <<<"$assin" || { echo "ASSINATURA DIFERENTE em $f"; exit 1; }
  info=$("$BT/aapt2" dump badging "$p")
  grep -q "package: name='$PACOTE' versionCode='$CODE' versionName='$VER'" <<<"$info" || { echo "pacote/versão errados em $f"; exit 1; }
  "$BT/zipalign" -c -P 16 4 "$p" || { echo "zipalign falhou em $f"; exit 1; }
  (cd "$SAIDA" && sha256sum "$f" > "$f.sha256")
done
grep -q "\"version\":\"$VER\"" "$SAIDA/web/version.json"

echo "== release $TAG"
if ! gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
  gh release create "$TAG" -R "$REPO" --title "Banca $VER" --notes-file "${NOTAS:-/dev/null}" --latest
fi
(cd "$SAIDA" && gh release upload "$TAG" -R "$REPO" --clobber "${APKS[@]}" $(printf '%s.sha256 ' "${APKS[@]}"))

echo "== conferindo o download da release (SHA-256 e content-type)"
declare -A SHA
for f in "${APKS[@]}"; do
  esperado=$(cut -d' ' -f1 "$SAIDA/$f.sha256")
  tmp=$(mktemp)
  ct=$(curl -sSL -o "$tmp" -w '%{content_type}' "$URLBASE/$f")
  got=$(sha256sum "$tmp" | cut -d' ' -f1); rm -f "$tmp"
  [ "$got" = "$esperado" ] || { echo "SHA DIFERENTE no download de $f"; exit 1; }
  [ "$ct" = "application/vnd.android.package-archive" ] || { echo "content-type errado em $f: $ct"; exit 1; }
  SHA[$f]=$esperado
  echo "ok $f $got"
done

echo "== painel web (gh-pages)"
git -C "$PAGES" pull -q --ff-only origin gh-pages
find "$PAGES" -mindepth 1 -maxdepth 1 ! -name .git ! -name teste -exec rm -rf {} +
cp -r "$SAIDA/web/." "$PAGES/"
rm -rf "$PAGES/teste" && mkdir -p "$PAGES/teste" && cp -r "$SAIDA/web-teste/." "$PAGES/teste/"
git -C "$PAGES" add -A
git -C "$PAGES" commit -qm "Painel web do Banca $VER" || true
git -C "$PAGES" push -q origin gh-pages
echo -n "esperando o site publicar $VER"
for _ in $(seq 1 60); do
  curl -s "${SITE}version.json?t=$(date +%s)" | grep -q "\"version\":\"$VER\"" && break
  echo -n .; sleep 10
done
curl -s "${SITE}version.json?t=$(date +%s)" | grep -q "\"version\":\"$VER\"" || { echo; echo "site ainda não publicou — NÃO forcei"; exit 1; }
echo " ok"

echo "== tabela de versões (forçar=$FORCAR)"
forcar=$([ "$FORCAR" = 1 ] && echo true || echo false)
arquivos=$(jq -n --arg p "https://github.com/$REPO/releases/tag/$TAG" \
  --arg u "$URLBASE/Banca-$VER.apk" --arg us "${SHA[Banca-$VER.apk]}" \
  --arg a "$URLBASE/Banca-$VER-arm64-v8a.apk" --arg as "${SHA[Banca-$VER-arm64-v8a.apk]}" \
  --arg b "$URLBASE/Banca-$VER-armeabi-v7a.apk" --arg bs "${SHA[Banca-$VER-armeabi-v7a.apk]}" \
  '{pagina:$p, universal:{url:$u,sha256:$us}, "arm64-v8a":{url:$a,sha256:$as}, "armeabi-v7a":{url:$b,sha256:$bs}}')
rpc() {
  curl -sS -f -X POST "$SUPA_URL/rest/v1/rpc/v3_publicar_versao" -H "apikey: $SUPA_KEY" -H "Content-Type: application/json" -d "$1"
  echo
}
# Android: o link "url" é o APK universal (é ele que as versões antigas, sem o instalador no app, abrem).
rpc "$(jq -n --arg k "$BANCA_PUBLICAR_CHAVE" --argjson c "$CODE" --arg n "$VER" --arg u "$URLBASE/Banca-$VER.apk" --argjson a "$arquivos" --argjson f "$forcar" \
  '{p_chave:$k, p_plataforma:"banca-android", p_code:$c, p_nome:$n, p_url:$u, p_arquivos:$a, p_forcar:$f}')"
rpc "$(jq -n --arg k "$BANCA_PUBLICAR_CHAVE" --argjson c "$CODE" --arg n "$VER" --arg u "$SITE" --argjson f "$forcar" \
  '{p_chave:$k, p_plataforma:"banca-web", p_code:$c, p_nome:$n, p_url:$u, p_forcar:$f}')"
# Windows: só força quando existir o .exe desta versão na release.
if gh release view "$TAG" -R "$REPO" --json assets -q '.assets[].name' | grep -qi '\.exe$\|windows.*\.zip$'; then
  rpc "$(jq -n --arg k "$BANCA_PUBLICAR_CHAVE" --argjson c "$CODE" --arg n "$VER" --arg u "https://github.com/$REPO/releases/tag/$TAG" --argjson f "$forcar" \
    '{p_chave:$k, p_plataforma:"banca-windows", p_code:$c, p_nome:$n, p_url:$u, p_forcar:$f}')"
else
  echo "(Windows: sem .exe nesta release — linha banca-windows não forçada)"
fi
echo "== pronto: Banca $VER publicado$([ "$FORCAR" = 1 ] && echo ' e obrigatório')"
