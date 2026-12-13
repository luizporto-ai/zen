// A flor do Zen (8 pétalas arredondadas) e as caras dele, como SVG em texto

export const CORAL = '#FF6B4A';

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
export const SELO = selo();

const CY = 48;
// pílula com o topo cortado: o olhar do Zen
const corte = (x, c) => {
  const w = 10, alt = 19, t = CY - alt / 2;
  return `<path d="M${x - 5} ${t + 3 - c} L${x + 5} ${t + 3 + c} L${x + 5} ${CY + alt / 2 - w / 2} A5 5 0 0 1 ${x - 5} ${CY + alt / 2 - w / 2} Z" fill="#fff" stroke="#fff" stroke-width="2" stroke-linejoin="round"/>`;
};
const pil = (x, w, h, dy = 0) => `<rect x="${x - w / 2}" y="${CY - h / 2 + dy}" width="${w}" height="${h}" rx="${w / 2}" fill="#fff"/>`;
const arco = (x) => `<path d="M${x - 6} ${CY} Q${x} ${CY + 6} ${x + 6} ${CY}" fill="none" stroke="#fff" stroke-width="4.6" stroke-linecap="round"/>`;
const linha = (x) => `<rect x="${x - 7}" y="${CY - 1.6}" width="14" height="3.2" rx="1.6" fill="#fff"/>`;

export const CARAS = {
  foco: corte(40, 1.4) + corte(60, -1.4),   // concentrado (o Zen de sempre)
  duvida: pil(40, 9, 8, 2) + pil(60, 9, 19), // um olho semicerrado: "hmm, sério?"
  triste: corte(40, -3) + corte(60, 3),      // corte invertido: olhinho caído
  dorme: arco(39) + arco(61),                // modo desligado
  pisca: linha(40) + linha(60),              // quadro da piscada
};

export function zenSvg(cara = 'foco', cor = CORAL) {
  if (!CARAS[cara]) throw new Error(`cara desconhecida: ${cara}`);
  return `<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100"><path d="${SELO}" fill="${cor}"/>` +
    `<g transform="translate(50 ${CY}) scale(1.32) translate(-50 ${-CY})">${CARAS[cara]}</g></svg>`;
}
