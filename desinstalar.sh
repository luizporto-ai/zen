#!/usr/bin/env bash
# Remove o Zen: tira o bloqueio, a extensão, o ajudante e as regras de DNS.
# O histórico em ~/.local/share/zen fica guardado (apague na mão se quiser).
set -euo pipefail
# no Mac o caminho é outro (app compilado + sudoers): mac/desinstalar-mac.sh
if [ "$(uname)" = Darwin ]; then exec "$(cd "$(dirname "$0")" && pwd)/mac/desinstalar-mac.sh" "$@"; fi
UUID=zen@flint.app.br
[ "$(id -u)" -ne 0 ] || { echo "Roda como o seu usuário, não como root (o sudo é pedido lá dentro)."; exit 1; }

echo "→ tirando o bloqueio do /etc/hosts"
# direto com sed (o sudo pede a senha do dono): o "off" do ajudante exige o pedido e a espera do Zen
sudo sed -i.vfbak '/^# >>> zen$/,/^# <<< zen$/d' /etc/hosts && sudo rm -f /etc/hosts.vfbak

echo "→ extensão"
python3 - "$UUID" <<'PY'
import ast, subprocess, sys
uuid = sys.argv[1]
atual = subprocess.run(['gsettings', 'get', 'org.gnome.shell', 'enabled-extensions'], capture_output=True, text=True).stdout.strip()
lista = ast.literal_eval(atual.replace('@as ', '')) if atual else []
if uuid in lista:
    lista.remove(uuid)
    subprocess.run(['gsettings', 'set', 'org.gnome.shell', 'enabled-extensions', str(lista)], check=True)
PY
rm -f "$HOME/.local/share/gnome-shell/extensions/$UUID"

echo "→ ajudante, polkit e regras de DNS"
sudo rm -f /usr/local/bin/zen-hosts /usr/share/polkit-1/actions/br.app.flint.zen.policy \
  /etc/opt/chrome/policies/managed/zen.json
FF=/etc/firefox/policies/policies.json
if [ -f "$FF" ] && [ "$(tr -d ' \n' < "$FF")" = '{"policies":{"DNSOverHTTPS":{"Enabled":false,"Locked":true}}}' ]; then
  sudo rm -f "$FF"
fi
rm -rf "$HOME/.local/share/fonts/zen" && fc-cache -f >/dev/null 2>&1 || true

echo
echo "Pronto. Sai e entra de novo na sessão pra florzinha sumir da barra."
