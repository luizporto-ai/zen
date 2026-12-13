import { test } from 'node:test';
import assert from 'node:assert/strict';
import { lerTrechos, somaEntre, periodo, resumo, diasSeguidos, duracao } from '../zen@flint.app.br/nucleo/stats.js';

// dezembro de 2026: dia 7 é segunda, dia 8 é terça
const T = (dia, h, mi = 0, mes = 11) => new Date(2026, mes, dia, h, mi).getTime();
const tr = (a, b, app = 'IntelliJ') => ({ inicio: a, fim: b, app });

test('lerTrechos pula linha quebrada e trecho invertido', () => {
  const texto = [
    '{"inicio":"2026-12-08T10:00:00-03:00","fim":"2026-12-08T11:00:00-03:00","app":"kitty","seg":3600}',
    'lixo{',
    '{"inicio":"2026-12-08T11:00:00-03:00","fim":"2026-12-08T10:00:00-03:00","app":"kitty","seg":1}',
    '',
  ].join('\n');
  const t = lerTrechos(texto);
  assert.equal(t.length, 1);
  assert.deepEqual(t[0], { inicio: T(8, 10), fim: T(8, 11), app: 'kitty' });
  assert.deepEqual(lerTrechos(''), []);
});

test('somaEntre corta nas bordas', () => {
  assert.equal(somaEntre([tr(T(8, 10), T(8, 12))], T(8, 11), T(8, 13)), 3600);
  assert.equal(somaEntre([tr(T(8, 10), T(8, 12))], T(8, 13), T(8, 14)), 0);
});

test('trecho que cruza a meia-noite é dividido entre os dias', () => {
  const r = resumo([tr(T(7, 23, 30), T(8, 0, 30))], 'dia', T(8, 12));
  assert.equal(r.total, 1800);
  assert.equal(r.barras.length, 24);
  assert.equal(r.barras[0].seg, 1800);
  assert.equal(r.anterior, 0); // ontem até as 12h: o trecho de ontem começou às 23h30
});

test('semana soma por dia e por app', () => {
  const t = [tr(T(7, 10), T(7, 11), 'kitty'), tr(T(8, 10), T(8, 12))];
  const r = resumo(t, 'semana', T(8, 23));
  assert.equal(r.total, 10800);
  assert.deepEqual(r.barras.slice(0, 3), [{ rotulo: 'seg', seg: 3600 }, { rotulo: 'ter', seg: 7200 }, { rotulo: 'qua', seg: 0 }]);
  assert.deepEqual(r.apps, [{ app: 'IntelliJ', seg: 7200 }, { app: 'kitty', seg: 3600 }]);
});

test('variação compara com o mesmo pedaço do período anterior', () => {
  const t = [tr(T(30, 10, 0, 10), T(30, 11, 0, 10)), tr(T(7, 10), T(7, 12))];
  const r = resumo(t, 'semana', T(7, 23));
  assert.equal(r.anterior, 3600);
  assert.equal(r.total, 7200);
  assert.equal(r.variacao, 100);
  assert.equal(resumo([], 'semana', T(7, 23)).variacao, null);
});

test('mês tem barras por semana', () => {
  assert.deepEqual(periodo('mes', T(8, 12)).baldes.map((b) => b.rotulo), ['1–7', '8–14', '15–21', '22–28', '29–31']);
  assert.deepEqual(periodo('semana', T(8, 12)).baldes.map((b) => b.rotulo), ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom']);
});

test('diasSeguidos conta a sequência e não quebra por hoje ainda estar vazio', () => {
  const meia = (d) => tr(T(d, 10), T(d, 10, 30));
  assert.equal(diasSeguidos([meia(6), meia(7)], T(8, 9)), 2);
  assert.equal(diasSeguidos([meia(6), meia(7), meia(8)], T(8, 12)), 3);
  assert.equal(diasSeguidos([meia(5), meia(7)], T(8, 12)), 1);
  assert.equal(diasSeguidos([], T(8, 12)), 0);
});

test('duracao escreve do jeito da barra', () => {
  assert.equal(duracao(8040), '2h 14m');
  assert.equal(duracao(2820), '47 min');
  assert.equal(duracao(3600), '1h 00m');
  assert.equal(duracao(0), '0 min');
});
