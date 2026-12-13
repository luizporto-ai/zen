// Decide se o momento conta como foco e corta o tempo em trechos (início, fim, app).
// Tudo puro: quem chama passa o relógio, pra dar pra testar sem GNOME.

// Com o Modo Code ligado tudo conta: o nome só serve pra mostrar nas Stats onde o tempo foi.
export function nomeDoApp(janela, config) {
  const classe = String(janela?.classe ?? '').toLowerCase();
  if (!classe) return 'Área de trabalho';
  const app = config.apps.find((a) => classe.includes(a.classe.toLowerCase()));
  if (app) return app.nome;
  if (config.navegadores.some((n) => classe.includes(n.toLowerCase()))) return 'Navegador';
  if (janela.nome) return String(janela.nome); // o Mac já dá o nome que aparece pro usuário
  // org.gnome.Nautilus → Nautilus, obsidian_obsidian (snap) → Obsidian, net.whatsapp.WhatsApp → WhatsApp
  const nome = String(janela.classe).split('.').pop().split('_')[0];
  return nome.charAt(0).toUpperCase() + nome.slice(1);
}

// sinais = { ligado, ativo, travado, dormindo, janela: { classe, nome? } | null }
// Só para de contar com o modo desligado, o PC parado, a tela travada ou em suspensão.
export function appAgora(sinais, config) {
  if (!sinais.ligado || !sinais.ativo || sinais.travado || sinais.dormindo) return null;
  return nomeDoApp(sinais.janela, config);
}

export class Contador {
  constructor(minSeg = 10) {
    this.aberto = null;
    this.minSeg = minSeg;
  }

  // app = o que conta agora (null = nada conta). fimMs recua o fim (ficou parado há X min).
  // Devolve o trecho que fechou, ou null.
  atualizar(app, agoraMs, fimMs = agoraMs) {
    let fechado = null;
    if (this.aberto && this.aberto.app !== app) {
      const fim = Math.max(this.aberto.inicio, Math.min(fimMs, agoraMs));
      const seg = Math.round((fim - this.aberto.inicio) / 1000);
      if (seg >= this.minSeg) fechado = { inicio: this.aberto.inicio, fim, app: this.aberto.app, seg };
      this.aberto = null;
    }
    if (!this.aberto && app) this.aberto = { inicio: agoraMs, app };
    return fechado;
  }

  segundosAbertos(agoraMs) {
    return this.aberto ? Math.max(0, Math.round((agoraMs - this.aberto.inicio) / 1000)) : 0;
  }
}

// trecho aberto que foi salvo antes de o PC desligar sem avisar: vira trecho fechado no próximo login
export function recuperar(salvo, minSeg = 10) {
  if (!salvo || typeof salvo.app !== 'string' || !Number.isFinite(salvo.inicio) || !Number.isFinite(salvo.fim)) return null;
  const seg = Math.round((salvo.fim - salvo.inicio) / 1000);
  return seg >= minSeg ? { inicio: salvo.inicio, fim: salvo.fim, app: salvo.app, seg } : null;
}

const dois = (n) => String(n).padStart(2, '0');

export function isoLocal(ms) {
  const d = new Date(ms), off = -d.getTimezoneOffset(), a = Math.abs(off);
  return `${d.getFullYear()}-${dois(d.getMonth() + 1)}-${dois(d.getDate())}T${dois(d.getHours())}:${dois(d.getMinutes())}:${dois(d.getSeconds())}` +
    `${off >= 0 ? '+' : '-'}${dois(Math.floor(a / 60))}:${dois(a % 60)}`;
}

export const paraLinha = (t) => JSON.stringify({ inicio: isoLocal(t.inicio), fim: isoLocal(t.fim), app: t.app, seg: t.seg });
