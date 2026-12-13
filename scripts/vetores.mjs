// Gera testes/vetores.json com a conta do nucleo/ em JS. O Windows (C#) confere que dá o mesmo.
// Rodar com TZ=America/Sao_Paulo (o npm run vetores já faz isso). O testes/vetores.test.js barra vetor velho.
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { normalizar, expandir } from '../zen@flint.app.br/nucleo/hosts.js';
import { lerTrechos, resumo, diasSeguidos, duracao, somaEntre } from '../zen@flint.app.br/nucleo/stats.js';
import { Contador, nomeDoApp, recuperar, isoLocal } from '../zen@flint.app.br/nucleo/trechos.js';
import { mesclar, PADRAO } from '../zen@flint.app.br/nucleo/config.js';

export function gerar() {
  const t = (s) => Date.parse(s);
  const linhas = [
    ['2026-12-07T09:00:00-03:00', '2026-12-07T10:30:00-03:00', 'VS Code'],
    ['2026-12-08T14:00:00-03:00', '2026-12-08T14:40:00-03:00', 'Navegador'],
    ['2026-12-09T23:30:00-03:00', '2026-12-10T00:45:00-03:00', 'Terminal'],
    ['2026-12-10T08:00:00-03:00', '2026-12-10T08:20:00-03:00', 'WhatsApp'],
    ['2026-12-11T10:00:00-03:00', '2026-12-11T11:00:00-03:00', 'VS Code'],
    ['2026-12-12T13:00:00-03:00', '2026-12-12T13:30:00-03:00', 'Navegador'],
    ['2026-12-13T09:00:00-03:00', '2026-12-13T09:10:00-03:00', 'VS Code'],
    ['2026-11-28T10:00:00-03:00', '2026-11-28T12:00:00-03:00', 'IntelliJ'],
    ['2026-12-01T10:00:00-03:00', '2026-12-01T10:30:00-03:00', 'Área de trabalho'],
  ];
  const historico = linhas.map(([a, b, app]) => JSON.stringify({ inicio: a, fim: b, app, seg: (t(b) - t(a)) / 1000 })).join('\n') +
    '\nlinha quebrada\n{"inicio":"x","fim":"y","app":"z"}\n{"inicio":"2026-12-05T10:00:00-03:00","fim":"2026-12-05T09:00:00-03:00","app":"ao contrário"}\n';
  const trechos = lerTrechos(historico);
  const agoras = ['2026-12-13T12:00:00-03:00', '2026-12-10T00:30:00-03:00', '2026-12-01T00:00:00-03:00', '2026-12-31T23:59:00-03:00'].map(t);
  const resumos = [];
  for (const agora of agoras)
    for (const tipo of ['dia', 'semana', 'mes']) {
      const r = resumo(trechos, tipo, agora);
      resumos.push({ agora, tipo, total: r.total, anterior: r.anterior, variacao: r.variacao,
        barras: r.barras.map((b) => [b.rotulo, b.seg]), apps: r.apps.map((a) => [a.app, a.seg]) });
    }
  const config = mesclar({ ...PADRAO, apps: [{ classe: 'code', nome: 'VS Code' }, { classe: 'idea64', nome: 'IntelliJ' }],
    navegadores: ['chrome', 'msedge', 'firefox'] });
  const janelas = [{ classe: 'Code', nome: 'Visual Studio Code' }, { classe: 'msedge', nome: 'Microsoft Edge' }, { classe: '' },
    { classe: 'WhatsApp', nome: 'WhatsApp' }, { classe: 'obsidian_obsidian' }, { classe: 'org.gnome.Nautilus' }, { classe: 'idea64', nome: 'IntelliJ IDEA' }];
  // uma tarde: abre, troca de app, fica parado (fim recuado), volta, desliga
  const passos = [['VS Code', 0, 0], ['VS Code', 30e3, 30e3], ['Navegador', 600e3, 600e3], ['Navegador', 605e3, 605e3],
    [null, 1500e3, 1200e3], ['Terminal', 1600e3, 1600e3], ['Terminal', 1605e3, 1605e3], [null, 1609e3, 1609e3], ['Slack', 1700e3, 1700e3], [null, 3000e3, 9999e3]];
  const base = t('2026-12-13T14:00:00-03:00');
  const c = new Contador();
  const contador = passos.map(([app, a, f]) => {
    const fechado = c.atualizar(app, base + a, base + f);
    return { app, agora: base + a, fim: base + f, fechado: fechado && [fechado.inicio, fechado.fim, fechado.app, fechado.seg], abertos: c.segundosAbertos(base + a + 5000) };
  });
  return {
    normalizar: ['Instagram.com', 'https://www.x.com/home?a=1', 'x.com:443', 'folha.com.br.', '  YouTube.com/watch ', 'não é site', 'a..b', 'localhost', 'x'.repeat(64) + '.com', 'http://m.tiktok.com#top', '']
      .map((e) => [e, normalizar(e)]),
    expandir: [[['x.com', 'm.tiktok.com', 'folha.com.br', 'X.com', 'lixo', 'www.reddit.com', 'bbc.co.uk']], [['instagram.com', 'i.instagram.com']]]
      .map(([s]) => [s, expandir(s)]),
    duracao: [0, 59, 60, 61, 3599, 3600, 3660, 7325, 86400].map((s) => [s, duracao(s)]),
    historico,
    nTrechos: trechos.length,
    soma: [[t('2026-12-09T00:00:00-03:00'), t('2026-12-10T00:00:00-03:00'), somaEntre(trechos, t('2026-12-09T00:00:00-03:00'), t('2026-12-10T00:00:00-03:00'))]],
    resumos,
    dias: [...agoras, t('2026-12-12T23:00:00-03:00'), t('2026-12-11T09:00:00-03:00')].map((a) => [a, diasSeguidos(trechos, a)]),
    config: { apps: config.apps, navegadores: config.navegadores },
    nomeDoApp: janelas.map((j) => [j, nomeDoApp(j, config)]),
    contador,
    recuperar: [[{ inicio: base, fim: base + 60e3, app: 'VS Code' }], [{ inicio: base, fim: base + 5e3, app: 'x' }], [{ inicio: 'a', fim: 2, app: 'x' }], [null], [{ inicio: base, fim: base + 61500, app: 3 }]]
      .map(([s]) => { const r = recuperar(s); return [s, r && [r.inicio, r.fim, r.app, r.seg]]; }),
    mesclar: [[{ sites: ['a.com'], apps: [{ classe: 'x', nome: 'X' }, { classe: '', nome: 'sem classe' }, null], navegadores: ['n'], minutosAteDesligar: 1 }],
      [{ sites: ['b.com'], apps: [], navegadores: [], minutosAteDesligar: '7' }]]
      .map(([s]) => { const r = mesclar(s); return [s, { sites: r.sites, apps: r.apps, navegadores: r.navegadores, minutosAteDesligar: r.minutosAteDesligar }]; }),
    isoLocal: [base, t('2026-01-01T00:00:00Z')].map((ms) => [ms, isoLocal(ms)]),
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const destino = fileURLToPath(new URL('../testes/vetores.json', import.meta.url));
  writeFileSync(destino, JSON.stringify(gerar(), null, 1) + '\n');
  console.log('vetores →', destino);
}
