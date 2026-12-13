#!/usr/bin/env bash
# Remove o Zen do Mac: tira o bloqueio, o app, o ajudante, a regra do sudo e o LaunchAgent.
# O histórico em ~/Library/Application Support/Zen fica guardado (apague na mão se quiser).
set -euo pipefail
ROTULO=br.app.flint.zen
[ "$(id -u)" -ne 0 ] || { echo "Roda como o seu usuário, não como root (o sudo é pedido lá dentro)."; exit 1; }

echo "→ fechando o app"
launchctl bootout "gui/$(id -u)/$ROTULO" 2>/dev/null || true
pkill -x Zen 2>/dev/null || true

echo "→ tirando o bloqueio do /etc/hosts"
# direto com sed (o sudo pede a senha do dono): o "off" do ajudante exige o pedido e a espera do Zen
if grep -q '^# >>> zen$' /etc/hosts && ! grep -q '^# <<< zen$' /etc/hosts; then
  echo "  O bloco do Zen no /etc/hosts está sem a linha do fim. Não vou apagar no escuro:"
  echo "  abra com 'sudo nano /etc/hosts' e apague da linha '# >>> zen' até as linhas 0.0.0.0/:: dele."
elif grep -q '^# >>> zen$' /etc/hosts; then
  sudo /usr/bin/sed -i.vfbak '/^# >>> zen$/,/^# <<< zen$/d' /etc/hosts
  sudo rm -f /etc/hosts.vfbak
  sudo /usr/bin/dscacheutil -flushcache
  sudo /usr/bin/killall -HUP mDNSResponder 2>/dev/null || true
fi

echo "→ ajudante, regra do sudo, app e LaunchAgent"
sudo rm -f /etc/sudoers.d/zen /Library/PrivilegedHelperTools/zen-hosts
rm -rf "$HOME/Applications/Zen.app" "$HOME/Library/LaunchAgents/$ROTULO.plist"
defaults delete "$ROTULO" 2>/dev/null || true

echo
echo "Pronto. O histórico do foco ficou em ~/Library/Application Support/Zen."
