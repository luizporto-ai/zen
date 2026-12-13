// GERADO por scripts/empacotar-nucleo.mjs. Não edite: mude zen@flint.app.br/nucleo/ ou mac/ponte.js e rode npm run pacote.
(() => {
'use strict';
// ---- config.js
// Configuração padrão do Zen e mescla com o que o usuário salvou em config.json.

const PADRAO = {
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
const PADRAO_MAC = {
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

function mesclar(salvo, base = PADRAO) {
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

// ---- hosts.js
// Normaliza o que o usuário digita e expande a lista de sites para o bloco do /etc/hosts.
// O hosts não aceita curinga: quem bloqueia x.com precisa listar www.x.com também.

const INICIO = '# >>> zen';

const HOST = /^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;
const SEGUNDO_NIVEL = ['com', 'net', 'org', 'gov', 'edu'];

function normalizar(entrada) {
  const d = String(entrada ?? '').trim().toLowerCase()
    .replace(/^[a-z]+:\/\//, '')
    .replace(/[/?#].*$/, '')
    .replace(/:\d+$/, '')
    .replace(/\.$/, '');
  return HOST.test(d) ? d : null;
}

// x.com e folha.com.br são raiz; m.tiktok.com e www.x.com não
function ehRaiz(d) {
  const p = d.split('.');
  return p.length === 2 || (p.length === 3 && SEGUNDO_NIVEL.includes(p[1]) && p[2].length === 2);
}

function expandir(sites) {
  const saida = [];
  for (const s of sites) {
    const d = normalizar(s);
    if (!d) continue;
    for (const x of ehRaiz(d) ? [d, `www.${d}`] : [d])
      if (!saida.includes(x)) saida.push(x);
  }
  return saida;
}

const temBloco = (texto) => String(texto ?? '').split('\n').some((l) => l.trim() === INICIO);

// ---- trechos.js
// Decide se o momento conta como foco e corta o tempo em trechos (início, fim, app).
// Tudo puro: quem chama passa o relógio, pra dar pra testar sem GNOME.

// Com o Modo Code ligado tudo conta: o nome só serve pra mostrar nas Stats onde o tempo foi.
function nomeDoApp(janela, config) {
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
function appAgora(sinais, config) {
  if (!sinais.ligado || !sinais.ativo || sinais.travado || sinais.dormindo) return null;
  return nomeDoApp(sinais.janela, config);
}

class Contador {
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
function recuperar(salvo, minSeg = 10) {
  if (!salvo || typeof salvo.app !== 'string' || !Number.isFinite(salvo.inicio) || !Number.isFinite(salvo.fim)) return null;
  const seg = Math.round((salvo.fim - salvo.inicio) / 1000);
  return seg >= minSeg ? { inicio: salvo.inicio, fim: salvo.fim, app: salvo.app, seg } : null;
}

const dois = (n) => String(n).padStart(2, '0');

function isoLocal(ms) {
  const d = new Date(ms), off = -d.getTimezoneOffset(), a = Math.abs(off);
  return `${d.getFullYear()}-${dois(d.getMonth() + 1)}-${dois(d.getDate())}T${dois(d.getHours())}:${dois(d.getMinutes())}:${dois(d.getSeconds())}` +
    `${off >= 0 ? '+' : '-'}${dois(Math.floor(a / 60))}:${dois(a % 60)}`;
}

const paraLinha = (t) => JSON.stringify({ inicio: isoLocal(t.inicio), fim: isoLocal(t.fim), app: t.app, seg: t.seg });

// ---- stats.js
// Soma os trechos do foco.jsonl em dia, semana e mês. Puro: recebe o texto e o relógio.

function lerTrechos(texto) {
  const saida = [];
  for (const linha of String(texto ?? '').split('\n')) {
    if (!linha.trim()) continue;
    try {
      const o = JSON.parse(linha), inicio = Date.parse(o.inicio), fim = Date.parse(o.fim);
      if (Number.isFinite(inicio) && Number.isFinite(fim) && fim > inicio)
        saida.push({ inicio, fim, app: String(o.app ?? '?') });
    } catch {
      // linha quebrada: pula
    }
  }
  return saida;
}

// segundos de foco dentro de [a, b)
function somaEntre(trechos, a, b) {
  let ms = 0;
  for (const t of trechos) ms += Math.max(0, Math.min(t.fim, b) - Math.max(t.inicio, a));
  return Math.round(ms / 1000);
}

const meiaNoite = (ms) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime(); };
const somaDias = (ms, n) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n).getTime(); };
const DIAS = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

// início do período, início do anterior e os baldes das barras
function periodo(tipo, agoraMs) {
  const hoje = meiaNoite(agoraMs), d = new Date(agoraMs);
  if (tipo === 'dia') {
    const baldes = Array.from({ length: 24 }, (_, h) => ({ rotulo: String(h), a: hoje + h * 3600e3, b: hoje + (h + 1) * 3600e3 }));
    return { inicio: hoje, anteriorInicio: somaDias(hoje, -1), baldes };
  }
  if (tipo === 'semana') {
    const segunda = somaDias(hoje, -((d.getDay() + 6) % 7));
    const baldes = DIAS.map((rotulo, i) => ({ rotulo, a: somaDias(segunda, i), b: somaDias(segunda, i + 1) }));
    return { inicio: segunda, anteriorInicio: somaDias(segunda, -7), baldes };
  }
  const inicio = new Date(d.getFullYear(), d.getMonth(), 1).getTime();
  const ultimo = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
  const baldes = [];
  for (let dia = 1; dia <= ultimo; dia += 7) {
    const fim = Math.min(dia + 6, ultimo);
    baldes.push({ rotulo: `${dia}–${fim}`, a: somaDias(inicio, dia - 1), b: somaDias(inicio, fim) });
  }
  return { inicio, anteriorInicio: new Date(d.getFullYear(), d.getMonth() - 1, 1).getTime(), baldes };
}

function resumo(trechos, tipo, agoraMs) {
  const p = periodo(tipo, agoraMs);
  const total = somaEntre(trechos, p.inicio, agoraMs);
  const anterior = somaEntre(trechos, p.anteriorInicio, Math.min(p.anteriorInicio + (agoraMs - p.inicio), p.inicio));
  const barras = p.baldes.map((x) => ({ rotulo: x.rotulo, seg: somaEntre(trechos, x.a, Math.min(x.b, agoraMs)) }));
  const porApp = new Map();
  for (const t of trechos) {
    const s = somaEntre([t], p.inicio, agoraMs);
    if (s) porApp.set(t.app, (porApp.get(t.app) ?? 0) + s);
  }
  const apps = [...porApp].map(([app, seg]) => ({ app, seg })).sort((a, b) => b.seg - a.seg);
  const variacao = anterior > 0 ? Math.round(((total - anterior) / anterior) * 100) : null;
  return { total, anterior, variacao, barras, apps };
}

// dias seguidos com pelo menos minSeg de foco; hoje vazio ainda não quebra a sequência
function diasSeguidos(trechos, agoraMs, minSeg = 25 * 60) {
  let dia = meiaNoite(agoraMs), n = 0;
  if (somaEntre(trechos, dia, agoraMs) < minSeg) dia = somaDias(dia, -1);
  while (n < 3650 && somaEntre(trechos, dia, somaDias(dia, 1)) >= minSeg) {
    n++;
    dia = somaDias(dia, -1);
  }
  return n;
}

function duracao(seg) {
  const m = Math.floor(seg / 60), h = Math.floor(m / 60);
  return h ? `${h}h ${String(m % 60).padStart(2, '0')}m` : `${m} min`;
}

// ---- zen-svg.js
// A flor do Zen (8 pétalas arredondadas) e as caras dele, como SVG em texto

const CORAL = '#FF6B4A';

// flor de 8 pétalas gordinhas
function selo(pontas = 8, interno = 0.82, k = 0.5, giro = 0.2) {
  const N = pontas * 2, v = [];
  for (let i = 0; i < N; i++) {
    const t = (i / N) * Math.PI * 2 - Math.PI / 2 + giro, r = i % 2 ? 47 * interno : 47;
    v.push([50 + r * Math.cos(t), 50 + r * Math.sin(t)]);
  }
  let d = '';
  v.forEach((p, i) => {
    const an = v[(i + N - 1) % N], pr = v[(i + 1) % N];
    const A = [p[0] + (an[0] - p[0]) * k, p[1] + (an[1] - p[1]) * k], B = [p[0] + (pr[0] - p[0]) * k, p[1] + (pr[1] - p[1]) * k];
    d += `${i ? 'L' : 'M'}${A[0].toFixed(1)},${A[1].toFixed(1)}Q${p[0].toFixed(1)},${p[1].toFixed(1)} ${B[0].toFixed(1)},${B[1].toFixed(1)}`;
  });
  return d + 'Z';
}
const SELO = selo();

const CY = 48;
// pílula com o topo cortado: o olhar do Zen
const corte = (x, c) => {
  const w = 10, alt = 19, t = CY - alt / 2;
  return `<path d="M${x - 5} ${t + 3 - c} L${x + 5} ${t + 3 + c} L${x + 5} ${CY + alt / 2 - w / 2} A5 5 0 0 1 ${x - 5} ${CY + alt / 2 - w / 2} Z" fill="#fff" stroke="#fff" stroke-width="2" stroke-linejoin="round"/>`;
};
const pil = (x, w, h, dy = 0) => `<rect x="${x - w / 2}" y="${CY - h / 2 + dy}" width="${w}" height="${h}" rx="${w / 2}" fill="#fff"/>`;
const arco = (x) => `<path d="M${x - 6} ${CY} Q${x} ${CY + 6} ${x + 6} ${CY}" fill="none" stroke="#fff" stroke-width="4.6" stroke-linecap="round"/>`;
const linha = (x) => `<rect x="${x - 7}" y="${CY - 1.6}" width="14" height="3.2" rx="1.6" fill="#fff"/>`;

const CARAS = {
  foco: corte(40, 1.4) + corte(60, -1.4),   // concentrado (o Zen de sempre)
  duvida: pil(40, 9, 8, 2) + pil(60, 9, 19), // um olho semicerrado: "hmm, sério?"
  triste: corte(40, -3) + corte(60, 3),      // corte invertido: olhinho caído
  dorme: arco(39) + arco(61),                // modo desligado
  pisca: linha(40) + linha(60),              // quadro da piscada
};

function zenSvg(cara = 'foco', cor = CORAL) {
  if (!CARAS[cara]) throw new Error(`cara desconhecida: ${cara}`);
  return `<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100"><path d="${SELO}" fill="${cor}"/>` +
    `<g transform="translate(50 ${CY}) scale(1.32) translate(-50 ${-CY})">${CARAS[cara]}</g></svg>`;
}

const VF = { PADRAO, PADRAO_MAC, mesclar, INICIO, normalizar, expandir, temBloco, nomeDoApp, appAgora, Contador, recuperar, isoLocal, paraLinha, lerTrechos, somaEntre, periodo, resumo, diasSeguidos, duracao, CORAL, SELO, CARAS, zenSvg };
// ---- ponte.js
// Ponte entre o app Swift e o núcleo. Tudo entra e sai como JSON por uma porta só, VF.chamar(nome, argsJSON),
// pra o lado Swift não precisar converter tipo nenhum (a resposta vem sempre como {"v": ...}). O estado do foco (o Contador) mora aqui dentro.
const P = {
  config: mesclar(null, PADRAO_MAC),
  contador: new Contador(),
  configurar(salvo) {
    P.config = mesclar(salvo, PADRAO_MAC);
    return P.config;
  },
  // sinais = { ligado, ativo, travado, dormindo, janela: { classe, nome } | null }; devolve o trecho que fechou
  atualizar(sinais, agora, fim) {
    return P.contador.atualizar(appAgora(sinais, P.config), agora, fim ?? agora);
  },
  segundosAbertos: (agora) => P.contador.segundosAbertos(agora),
  aberto(agora) {
    const a = P.contador.aberto;
    return a ? { inicio: a.inicio, fim: agora, app: a.app } : null;
  },
  recuperar: (salvo) => recuperar(salvo),
  paraLinha: (t) => paraLinha(t),
  resumo: (texto, tipo, agora) => resumo(lerTrechos(texto), tipo, agora),
  diasSeguidos: (texto, agora) => diasSeguidos(lerTrechos(texto), agora),
  somaEntre: (texto, a, b) => somaEntre(lerTrechos(texto), a, b),
  duracao: (seg) => duracao(seg),
  normalizar: (s) => normalizar(s),
  expandir: (sites) => expandir(sites),
  temBloco: (texto) => temBloco(texto),
  selo: () => SELO,
};
VF.chamar = (nome, args) => {
  if (typeof P[nome] !== 'function') throw new Error(`ponte: função desconhecida ${nome}`);
  const r = P[nome](...JSON.parse(args));
  return JSON.stringify({ v: r === undefined ? null : r }); // envelope: o Swift nunca decodifica um null solto
};

globalThis.VF = VF;
})();
