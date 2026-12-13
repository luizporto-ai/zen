import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

// ZEN_AJUDANTE troca o ajudante testado: no Windows é o .exe em C#, que tem que passar nos mesmos testes
const AJUDANTE = process.env.ZEN_AJUDANTE || join(dirname(fileURLToPath(import.meta.url)), '..', 'ajudante', 'zen-hosts');
const BASE = '127.0.0.1 localhost\n::1 ip6-localhost\n';

function hostsFalso(conteudo = BASE) {
  const f = join(mkdtempSync(join(tmpdir(), 'vf-')), 'hosts');
  writeFileSync(f, conteudo);
  return f;
}
const roda = (f, ...args) => spawnSync(AJUDANTE, args, { env: { ...process.env, ZEN_HOSTS: f }, encoding: 'utf8' });
const ler = (f) => readFileSync(f, 'utf8');
// relógio de mentira: o ajudante lê ZEN_AGORA (só em teste; pkexec e sudo limpam o ambiente)
const comRelogio = (f, agora, ...args) => spawnSync(AJUDANTE, args, { env: { ...process.env, ZEN_HOSTS: f, ZEN_AGORA: String(agora) }, encoding: 'utf8' });

test('on escreve o bloco no fim sem mexer no resto', () => {
  const f = hostsFalso();
  const r = roda(f, 'on', 'instagram.com', 'www.instagram.com');
  assert.equal(r.status, 0, r.stderr);
  assert.equal(ler(f), BASE + '\n# >>> zen\n0.0.0.0 instagram.com\n:: instagram.com\n0.0.0.0 www.instagram.com\n:: www.instagram.com\n# <<< zen\n');
});

test('on com o modo ligado só acrescenta: não dá pra soltar site sem a espera', () => {
  const f = hostsFalso();
  roda(f, 'on', 'instagram.com');
  assert.equal(roda(f, 'on', 'example.com').status, 0);
  assert.equal(ler(f).split('# >>> zen').length, 2);
  assert.ok(ler(f).includes('0.0.0.0 example.com'));
  assert.ok(ler(f).includes('0.0.0.0 instagram.com'), 'o instagram continuou trancado');
});

test('on troca a lista inteira só com pedido válido (55 s a 10 min)', () => {
  const f = hostsFalso();
  roda(f, 'on', 'a.com');
  comRelogio(f, 1000, 'pedir-off');
  comRelogio(f, 1010, 'on', 'b.com');                  // 10 s: cedo, só acrescenta (e cancela o pedido)
  assert.ok(ler(f).includes('a.com') && !ler(f).includes('pedido'));
  comRelogio(f, 2000, 'pedir-off');
  assert.equal(comRelogio(f, 2060, 'on', 'b.com').status, 0);
  assert.ok(ler(f).includes('0.0.0.0 b.com'));
  assert.ok(!ler(f).includes('a.com'));
});

test('domínio com quebra de linha no fim é recusado', () => {
  const f = hostsFalso();
  assert.equal(roda(f, 'on', 'tiktok.com\n').status, 2);
  assert.equal(ler(f), BASE);
});

test('off devolve o hosts como era (depois do pedido e da espera)', () => {
  const f = hostsFalso();
  roda(f, 'on', 'x.com');
  assert.equal(comRelogio(f, 1000, 'pedir-off').status, 0);
  const r = comRelogio(f, 1060, 'off');
  assert.equal(r.status, 0, r.stderr);
  assert.equal(ler(f), BASE);
});

// o atrito pra desligar mora no ajudante: quem chama ele direto também espera
test('off sem pedido antes é recusado', () => {
  const f = hostsFalso();
  roda(f, 'on', 'x.com');
  const r = comRelogio(f, 1000, 'off');
  assert.equal(r.status, 2);
  assert.match(r.stderr, /pedir-off/);
  assert.ok(ler(f).includes('0.0.0.0 x.com'));
});

test('off só passa 55 s depois do pedido (a interface conta 60)', () => {
  const f = hostsFalso();
  comRelogio(f, 1000, 'on', 'x.com', 'y.com');
  assert.equal(comRelogio(f, 1000, 'pedir-off').status, 0);
  assert.ok(ler(f).includes('0.0.0.0 x.com') && ler(f).includes('0.0.0.0 y.com'), 'o pedido não pode soltar o bloqueio');
  const cedo = comRelogio(f, 1054, 'off');
  assert.equal(cedo.status, 2);
  assert.match(cedo.stderr, /espere 1s/);
  assert.equal(comRelogio(f, 1055, 'off').status, 0);
  assert.equal(ler(f), BASE);
});

test('pedido velho (mais de 10 min) não vale', () => {
  const f = hostsFalso();
  comRelogio(f, 1000, 'on', 'x.com');
  comRelogio(f, 1000, 'pedir-off');
  assert.equal(comRelogio(f, 1601, 'off').status, 2);
  assert.equal(comRelogio(f, 1600, 'off').status, 0);
});

test('on de novo apaga o pedido', () => {
  const f = hostsFalso();
  comRelogio(f, 1000, 'on', 'x.com');
  comRelogio(f, 1000, 'pedir-off');
  comRelogio(f, 1010, 'on', 'x.com', 'y.com');
  assert.ok(!ler(f).includes('pedido'));
  assert.equal(comRelogio(f, 1100, 'off').status, 2);
});

test('pedir-off sem Modo Code ligado é recusado; off desligado não faz mal', () => {
  const f = hostsFalso();
  assert.equal(roda(f, 'pedir-off').status, 2);
  assert.equal(roda(f, 'off').status, 0);
  assert.equal(ler(f), BASE);
});

test('pedido adulterado no arquivo não vale como pedido', () => {
  const f = hostsFalso(BASE + '\n# >>> zen\n# zen pedido abc\n0.0.0.0 x.com\n:: x.com\n# <<< zen\n');
  assert.equal(comRelogio(f, 5000, 'off').status, 2);
});

test('status diz on ou off', () => {
  const f = hostsFalso();
  assert.equal(roda(f, 'status').stdout.trim(), 'off');
  roda(f, 'on', 'x.com');
  assert.equal(roda(f, 'status').stdout.trim(), 'on');
});

test('recusa domínio esquisito e não toca no arquivo', () => {
  const f = hostsFalso();
  assert.equal(roda(f, 'on', 'x.com; rm -rf /').status, 2);
  assert.equal(roda(f, 'on', 'x.com', '-rf').status, 2);
  assert.equal(ler(f), BASE);
});

test('on sem domínio e comando desconhecido são recusados', () => {
  const f = hostsFalso();
  assert.equal(roda(f, 'on').status, 2);
  assert.equal(roda(f, 'apagar').status, 2);
  assert.equal(roda(f).status, 2);
  assert.equal(ler(f), BASE);
});

test('bloco corrompido (sem fim) é limpo sem apagar linhas dos outros', () => {
  const f = hostsFalso(BASE + '# >>> zen\n0.0.0.0 x.com\n:: x.com\n192.168.0.5 nas\n');
  assert.equal(roda(f, 'off').status, 0);
  assert.equal(ler(f), BASE + '192.168.0.5 nas\n');
});

// domínios que mantêm o sistema seguro (atualização, certificado, horário, antivírus) nunca entram no bloco
const fontesFalsas = () => {
  const d = mkdtempSync(join(tmpdir(), 'vf-fontes-'));
  writeFileSync(join(d, 'sources.list'), 'deb https://pkgs.exemplo-repo.com/apt stable main\n');
  return d;
};
const rodaCom = (f, fontes, ...args) => spawnSync(AJUDANTE, args, { env: { ...process.env, ZEN_HOSTS: f, ZEN_FONTES: fontes }, encoding: 'utf8' });

test('on ignora domínio protegido e bloqueia o resto', () => {
  const f = hostsFalso();
  const r = roda(f, 'on', 'instagram.com', 'security.ubuntu.com', 'update.microsoft.com', 'ocsp.digicert.com');
  assert.equal(r.status, 0, r.stderr);
  assert.ok(ler(f).includes('0.0.0.0 instagram.com'));
  for (const d of ['security.ubuntu.com', 'update.microsoft.com', 'ocsp.digicert.com']) {
    assert.ok(!ler(f).includes(d), `${d} entrou no bloco`);
    assert.ok(r.stderr.includes(d), `não avisou sobre ${d}`);
  }
});

test('protege pelo sufixo, mas não por pedaço de nome', () => {
  const f = hostsFalso();
  roda(f, 'on', 'x.com', 'qualquer.coisa.ubuntu.com', 'meuubuntu.com', 'ubuntu.com.golpe.net');
  assert.ok(!ler(f).includes('qualquer.coisa.ubuntu.com'));
  assert.ok(ler(f).includes('0.0.0.0 meuubuntu.com'));
  assert.ok(ler(f).includes('0.0.0.0 ubuntu.com.golpe.net'));
});

test('protege os repositórios que o próprio PC usa (fontes do apt)', () => {
  const f = hostsFalso();
  const r = rodaCom(f, fontesFalsas(), 'on', 'x.com', 'pkgs.exemplo-repo.com');
  assert.equal(r.status, 0, r.stderr);
  assert.ok(!ler(f).includes('pkgs.exemplo-repo.com'));
});

test('on só com protegidos é recusado e não toca no arquivo', () => {
  const f = hostsFalso();
  assert.equal(roda(f, 'on', 'security.ubuntu.com').status, 2);
  assert.equal(ler(f), BASE);
});

test('checar diz o motivo sem precisar de root nem mexer no hosts', () => {
  const f = hostsFalso();
  const r = rodaCom(f, fontesFalsas(), 'checar', 'instagram.com', 'archive.ubuntu.com', 'pkgs.exemplo-repo.com');
  assert.equal(r.status, 0, r.stderr);
  const linhas = r.stdout.trim().split('\n');
  assert.equal(linhas[0], 'livre instagram.com');
  assert.match(linhas[1], /^protegido archive\.ubuntu\.com /);
  assert.match(linhas[2], /^protegido pkgs\.exemplo-repo\.com /);
  assert.equal(ler(f), BASE);
});

test('a lista padrão do Zen não tem nada protegido', async () => {
  const { PADRAO } = await import('../zen@flint.app.br/nucleo/config.js');
  const { expandir } = await import('../zen@flint.app.br/nucleo/hosts.js');
  const r = roda(hostsFalso(), 'checar', ...expandir(PADRAO.sites));
  assert.ok(!r.stdout.includes('protegido'), r.stdout);
});
