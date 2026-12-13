#!/usr/bin/env bash
# Compila o Zen.app no próprio Mac. Só precisa das Command Line Tools (xcode-select --install).
# Uso: mac/build.sh [pasta de destino]   (padrão: ~/Applications)
# Pula a compilação se nada mudou: recompilar à toa troca a assinatura do app.
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
DESTINO="${1:-$HOME/Applications}/Zen.app"
VERSAO="$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$AQUI/../package.json")"
HASH="$( (cat "$AQUI"/Fontes/*.swift "$AQUI/Info.plist" "$AQUI/Recursos/nucleo.js"; echo "$VERSAO"; uname -m) | shasum -a 256 | cut -c1-16)"
if [ -f "$DESTINO/Contents/Resources/build-hash" ] && [ "$(cat "$DESTINO/Contents/Resources/build-hash")" = "$HASH" ]; then
  echo "→ o app já está na versão do código"
  exit 0
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/zen-build.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
APP="$TMP/Zen.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "→ compilando ($(uname -m), macOS 13 ou mais novo)"
swiftc -O -swift-version 5 -parse-as-library \
  -target "$(uname -m)-apple-macos13.0" \
  -framework AppKit -framework SwiftUI -framework JavaScriptCore -framework Carbon \
  "$AQUI"/Fontes/*.swift -o "$APP/Contents/MacOS/Zen"

sed "s/__VERSAO__/${VERSAO:-0.0.0}/g" "$AQUI/Info.plist" > "$APP/Contents/Info.plist"
cp "$AQUI/Recursos/nucleo.js" "$APP/Contents/Resources/"
echo "$HASH" > "$APP/Contents/Resources/build-hash"
# assinatura ad-hoc do pacote inteiro (o binário sozinho o linker já assina no Apple Silicon)
codesign --force --sign - --identifier br.app.flint.zen "$APP"

mkdir -p "$(dirname "$DESTINO")"
rm -rf "$DESTINO"
mv "$APP" "$DESTINO"
xattr -dr com.apple.quarantine "$DESTINO" 2>/dev/null || true
echo "→ $DESTINO"
