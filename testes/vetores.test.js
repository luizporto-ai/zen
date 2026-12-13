// Os vetores que o Windows confere (win/Fontes/Autoteste.cs) têm que bater com a conta atual do JS.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { gerar } from '../scripts/vetores.mjs';

test('testes/vetores.json está em dia com o núcleo (rode npm run vetores)', () => {
  const salvo = JSON.parse(readFileSync(new URL('./vetores.json', import.meta.url), 'utf8'));
  assert.deepEqual(salvo, JSON.parse(JSON.stringify(gerar())));
});
