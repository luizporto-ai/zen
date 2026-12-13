#!/usr/bin/env bash
# Instala o Zen no Mac: compila o app aqui mesmo (sem conta paga da Apple), instala o ajudante
# root + a regra do sudo que libera só ele, e liga o "abrir junto com o Mac".
# Rodar como o seu usuário (o sudo pede a senha uma vez): ./instalar.sh
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
RAIZ="$(dirname "$AQUI")"
AJUDANTE=/Library/PrivilegedHelperTools/zen-hosts
REGRA=/etc/sudoers.d/zen
ROTULO=br.app.flint.zen
APP="$HOME/Applications/Zen.app"
PLIST="$HOME/Library/LaunchAgents/$ROTULO.plist"
EU="$(id -un)"

[ "$(id -u)" -ne 0 ] || { echo "Roda como o seu usuário, não como root (o sudo é pedido lá dentro)."; exit 1; }
VERSAO_MAC="$(sw_vers -productVersion)"
[ "${VERSAO_MAC%%.*}" -ge 13 ] || { echo "Precisa do macOS 13 (Ventura) ou mais novo. Este é o $VERSAO_MAC."; exit 1; }

echo "→ conferindo as ferramentas da Apple"
if ! xcode-select -p >/dev/null 2>&1; then
  echo "  Falta o Command Line Tools (o compilador da Apple, grátis). Abrindo o instalador dele..."
  xcode-select --install 2>/dev/null || true
  echo "  Quando terminar, rode ./instalar.sh de novo."
  exit 1
fi
# O ajudante roda como root sem senha, então o python dele não pode ser mexível por ninguém além do root.
# /usr/bin/python3 é só um atalho pro Xcode escolhido, que pode ser um Xcode.app do próprio usuário:
# por isso o ajudante aponta direto pro python das Command Line Tools, e conferimos o dono de tudo.
PY=/Library/Developer/CommandLineTools/usr/bin/python3
if [ ! -x "$PY" ]; then
  echo "  Falta o Command Line Tools (o Xcode sozinho não serve: o python dele pode ser alterado sem senha)."
  xcode-select --install 2>/dev/null || true
  echo "  Quando terminar, rode ./instalar.sh de novo."
  exit 1
fi
"$PY" -I -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)' \
  || { echo "  O python3 do Command Line Tools precisa ser 3.9 ou mais novo. Atualize em Ajustes → Atualização de Software."; exit 1; }
CLT=/Library/Developer/CommandLineTools
ALHEIO="$(find "$CLT" \( ! -user root -o -perm -g+w -o -perm -o+w \) ! -type l -print 2>/dev/null | head -1)"
if [ -n "$ALHEIO" ]; then
  echo "  Tem arquivo do Command Line Tools que não é só do root: $ALHEIO"
  echo "  Não vou dar poder de root a esse python. Reinstale o Command Line Tools e rode de novo."
  exit 1
fi

echo "→ compilando o app (a primeira vez leva uns minutos)"
bash "$AQUI/build.sh" "$HOME/Applications"

echo "→ ajudante root (pede a senha do Mac)"
sudo install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools
# copia já pra pasta do root e só lá dentro troca a 1ª linha e põe no lugar (nada fica numa pasta do usuário no meio)
sudo install -o root -g wheel -m 700 "$RAIZ/ajudante/zen-hosts" "$AJUDANTE.novo"
sudo /usr/bin/sed -i '' "1s|.*|#!$PY -I|" "$AJUDANTE.novo"
sudo chmod 755 "$AJUDANTE.novo"
sudo mv -f "$AJUDANTE.novo" "$AJUDANTE"

echo "→ regra do sudo: libera só o ajudante, sem senha, só pra $EU"
if ! sudo grep -Eq '^[#@]includedir /private/etc/sudoers.d' /etc/sudoers; then
  echo "  O /etc/sudoers deste Mac não lê a pasta sudoers.d (alguém mexeu nele). Não vou tocar no arquivo principal."
  echo "  Abre uma issue: https://github.com/luizporto-ai/zen/issues"
  exit 1
fi
# escrita direto num arquivo do root (nome com ponto o sudo ignora), validado e só então posto no lugar
NOVA="/etc/sudoers.d/.zen.novo"
printf '%s ALL=(root) NOPASSWD: %s\n' "$EU" "$AJUDANTE" | sudo tee "$NOVA" >/dev/null
sudo chown root:wheel "$NOVA"
sudo chmod 440 "$NOVA"
if ! sudo visudo -cf "$NOVA" >/dev/null; then   # regra inválida nunca entra (quebraria o sudo do Mac)
  sudo rm -f "$NOVA"
  echo "  A regra do sudo saiu inválida. Nada foi instalado nela."
  exit 1
fi
sudo mv -f "$NOVA" "$REGRA"
sudo -k
sudo -n "$AJUDANTE" status >/dev/null || { echo "  A regra do sudo não funcionou. Abre uma issue com a saída acima."; exit 1; }

echo "→ abrir junto com o Mac"
mkdir -p "$(dirname "$PLIST")"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$ROTULO</string>
	<key>ProgramArguments</key>
	<array>
		<string>$APP/Contents/MacOS/Zen</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<dict>
		<key>SuccessfulExit</key>
		<false/>
	</dict>
	<key>ProcessType</key>
	<string>Interactive</string>
</dict>
</plist>
PLIST
plutil -lint "$PLIST" >/dev/null
# fecha a versão antiga (se houver) e sobe a nova
launchctl bootout "gui/$(id -u)/$ROTULO" 2>/dev/null || true
pkill -x Zen 2>/dev/null || true
for tentativa in 1 2 3 4 5; do
  if launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null; then break; fi
  [ "$tentativa" = 5 ] && { echo "  Não consegui ligar o LaunchAgent. Abrindo o app direto."; open "$APP"; }
  sleep 1
done

# Firefox com DNS seguro lê o hosts uma vez só, quando abre
if grep -qsE 'user_pref\("network\.trr\.mode", [23]\)' "$HOME/Library/Application Support/Firefox/Profiles/"*/prefs.js; then
  echo
  echo "  ATENÇÃO: o seu Firefox está com DNS seguro ligado. Depois de ligar o Modo Code, feche e abra o Firefox"
  echo "  (ou desligue em Ajustes → Privacidade → DNS sobre HTTPS) pro bloqueio pegar nele."
fi

echo
echo "Pronto. A florzinha está na barra de cima, perto do relógio."
echo "  • Clique nela pra abrir. Clique direito: menu com Sair e \"Iniciar com o Mac\"."
echo "  • Sumiu (Mac com notch e barra cheia)? ⌃⌥⌘V abre o painel."
echo "  • O Mac está em beta: se algo parecer errado, o roteiro de teste é docs/estudos/macos-visual.md"
echo "    e a issue é em https://github.com/luizporto-ai/zen/issues/new?template=teste-no-mac.md"
