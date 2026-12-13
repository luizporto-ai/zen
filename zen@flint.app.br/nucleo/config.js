// Configuração padrão do Zen e mescla com o que o usuário salvou em config.json.

export const PADRAO = {
  sites: [
    'instagram.com', 'i.instagram.com', 'l.instagram.com',
    'tiktok.com', 'm.tiktok.com', 'vm.tiktok.com',
    'youtube.com', 'm.youtube.com', 'youtu.be', 'youtube-nocookie.com',
  ],
  // com o Modo Code ligado TUDO conta; estas listas só dão nome ao app nas Stats.
  // Comparação por "contém" na classe da janela (wm_class), sem diferenciar maiúscula
  apps: [
    { classe: 'jetbrains-idea', nome: 'IntelliJ' },
    { classe: 'code', nome: 'VS Code' },
    { classe: 'kitty', nome: 'kitty' },
  ],
  navegadores: ['firefox', 'google-chrome', 'chromium'],
  // PC parado esse tempo (sem mouse nem teclado): o relógio para e o Modo Code desliga sozinho
  minutosAteDesligar: 5,
};

// No Mac a "classe" é o bundle id do app em foco (NSWorkspace). Mesmo bloqueio, mesma regra.
export const PADRAO_MAC = {
  ...PADRAO,
  apps: [
    { classe: 'com.microsoft.vscode', nome: 'VS Code' },
    { classe: 'com.jetbrains.', nome: 'JetBrains' },
    { classe: 'com.apple.dt.xcode', nome: 'Xcode' },
    { classe: 'dev.zed.zed', nome: 'Zed' },
    { classe: 'com.todesktop.230313mzl4w4u92', nome: 'Cursor' },
    { classe: 'com.apple.terminal', nome: 'Terminal' },
    { classe: 'com.googlecode.iterm2', nome: 'iTerm' },
    { classe: 'net.kovidgoyal.kitty', nome: 'kitty' },
    { classe: 'com.mitchellh.ghostty', nome: 'Ghostty' },
    { classe: 'dev.warp.warp', nome: 'Warp' },
  ],
  navegadores: ['org.mozilla.firefox', 'com.google.chrome', 'com.apple.safari', 'com.brave.browser',
    'company.thebrowser.browser', 'com.microsoft.edgemac', 'com.operasoftware.opera', 'com.vivaldi.vivaldi'],
};

export function mesclar(salvo, base = PADRAO) {
  const s = salvo && typeof salvo === 'object' ? salvo : {};
  const lista = (v, p) => (Array.isArray(v) ? v : p);
  return {
    sites: lista(s.sites, base.sites),
    apps: lista(s.apps, base.apps).filter((a) => a && a.classe && a.nome),
    navegadores: lista(s.navegadores, base.navegadores),
    // minutosParado e palavras (versão antiga) ficam pra trás de propósito: a regra mudou
    minutosAteDesligar: Number(s.minutosAteDesligar) >= 2 ? Number(s.minutosAteDesligar) : base.minutosAteDesligar,
  };
}
