// Soma os trechos do foco.jsonl em dia, semana e mês. Puro: recebe o texto e o relógio.

export function lerTrechos(texto) {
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
export function somaEntre(trechos, a, b) {
  let ms = 0;
  for (const t of trechos) ms += Math.max(0, Math.min(t.fim, b) - Math.max(t.inicio, a));
  return Math.round(ms / 1000);
}

const meiaNoite = (ms) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime(); };
const somaDias = (ms, n) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n).getTime(); };
const DIAS = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

// início do período, início do anterior e os baldes das barras
export function periodo(tipo, agoraMs) {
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

export function resumo(trechos, tipo, agoraMs) {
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
export function diasSeguidos(trechos, agoraMs, minSeg = 25 * 60) {
  let dia = meiaNoite(agoraMs), n = 0;
  if (somaEntre(trechos, dia, agoraMs) < minSeg) dia = somaDias(dia, -1);
  while (n < 3650 && somaEntre(trechos, dia, somaDias(dia, 1)) >= minSeg) {
    n++;
    dia = somaDias(dia, -1);
  }
  return n;
}

export function duracao(seg) {
  const m = Math.floor(seg / 60), h = Math.floor(m / 60);
  return h ? `${h}h ${String(m % 60).padStart(2, '0')}m` : `${m} min`;
}
