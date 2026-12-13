#!/usr/bin/env bash
# Instala o Zen: ajudante root + polkit + DNS seguro desligado + fontes + extensão.
# Rodar como o seu usuário (o sudo pede a senha uma vez): ./instalar.sh
set -euo pipefail
# no Mac o caminho é outro (app compilado + sudoers): mac/instalar-mac.sh
if [ "$(uname)" = Darwin ]; then exec "$(cd "$(dirname "$0")" && pwd)/mac/instalar-mac.sh" "$@"; fi
AQUI="$(cd "$(dirname "$0")" && pwd)"
UUID=zen@flint.app.br
[ "$(id -u)" -ne 0 ] || { echo "Roda como o seu usuário, não como root (o sudo é pedido lá dentro)."; exit 1; }

echo "→ ajudante e polkit (pede senha)"
sudo install -o root -g root -m 755 "$AQUI/ajudante/zen-hosts" /usr/local/bin/zen-hosts
sudo install -o root -g root -m 644 "$AQUI/ajudante/br.app.flint.zen.policy" /usr/share/polkit-1/actions/br.app.flint.zen.policy

echo "→ desligando o DNS seguro, que passa por cima do /etc/hosts"
FF=/etc/firefox/policies/policies.json
if [ ! -e "$FF" ]; then
  sudo install -d -m 755 /etc/firefox/policies
  echo '{"policies":{"DNSOverHTTPS":{"Enabled":false,"Locked":true}}}' | sudo tee "$FF" >/dev/null
elif ! grep -q DNSOverHTTPS "$FF"; then
  echo "  ATENÇÃO: $FF já existe. Acrescente dentro de \"policies\": \"DNSOverHTTPS\": {\"Enabled\": false, \"Locked\": true}"
fi
sudo install -d -m 755 /etc/opt/chrome/policies/managed
echo '{"DnsOverHttpsMode":"off"}' | sudo tee /etc/opt/chrome/policies/managed/zen.json >/dev/null

echo "→ fontes do Total (Bricolage Grotesque + DM Sans)"
FONTES="$HOME/.local/share/fonts/zen"
mkdir -p "$FONTES"
baixa() { [ -s "$FONTES/$2" ] || curl -fsSL -o "$FONTES/$2" "$1"; }
baixa 'https://github.com/google/fonts/raw/main/ofl/bricolagegrotesque/BricolageGrotesque%5Bopsz%2Cwdth%2Cwght%5D.ttf' BricolageGrotesque.ttf
baixa 'https://github.com/google/fonts/raw/main/ofl/dmsans/DMSans%5Bopsz%2Cwght%5D.ttf' DMSans.ttf
fc-cache -f "$FONTES" >/dev/null

echo "→ extensão"
mkdir -p "$HOME/.local/share/gnome-shell/extensions"
ln -sfn "$AQUI/$UUID" "$HOME/.local/share/gnome-shell/extensions/$UUID"
# no Wayland o shell só enxerga extensão nova depois do relogin: liga direto na lista do gsettings
python3 - "$UUID" <<'PY'
import ast, subprocess, sys
uuid = sys.argv[1]
atual = subprocess.run(['gsettings', 'get', 'org.gnome.shell', 'enabled-extensions'], capture_output=True, text=True).stdout.strip()
lista = ast.literal_eval(atual.replace('@as ', '')) if atual else []
if uuid not in lista:
    lista.append(uuid)
    subprocess.run(['gsettings', 'set', 'org.gnome.shell', 'enabled-extensions', str(lista)], check=True)
PY

echo
echo "Pronto. Agora:"
echo "  1. Sai e entra de novo na sessão (Wayland só carrega extensão nova assim)."
echo "  2. Fecha e abre o Firefox e o Chrome, pra eles lerem a política de DNS."
