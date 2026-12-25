// Mesure des réponses des assistants : exemples fictifs, aucun résultat réel.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { test } from 'node:test';
import { bilan, erreurs, phrase, QUESTIONS, type Releve } from '../../scripts/ops/reponses-ia';

const base = { canal: 'application', mesure: true, nom: false, citation: 'aucune', preuve: 'https://www.instagram.com/cafe.fictif/' } as const;
const r = (over: Partial<Releve>): Releve => ({ service: 'chatgpt', question: 'adresse', verdict: 'correcte', ...base, ...over });

test('réponse exacte sans citation : comptée exacte, ni nom ni URL', () => {
  const l = bilan([r({})])['chatgpt · application · fixe'];
  assert.deepEqual([l.mesures, l.correctes, l.noms, l.citations, l.citationsErronees], [1, 1, 0, 0, 0]);
});

test('citation erronée : l’URL citée ne compte pas comme une citation qui étaye', () => {
  const l = bilan([r({ verdict: 'fausse-ouverture', nom: true, citation: 'erronee' })])['chatgpt · application · fixe'];
  assert.deepEqual([l.faussesOuvertures, l.noms, l.citations, l.citationsErronees], [1, 1, 0, 1]);
});

test('service indisponible : hors des dénominateurs, affiché « non mesuré »', () => {
  const b = bilan([{ service: 'gemini', question: 'adresse', canal: 'application', mesure: false }, r({ service: 'perplexity' }), { service: 'perplexity', question: 'pause', canal: 'application', mesure: false }]);
  assert.equal(phrase(b['gemini · application · fixe']), 'non mesuré (1)');
  assert.match(phrase(b['perplexity · application · fixe']), /^exactes 1\/1, .*nom cité 0\/1, .*non mesurés 1$/);
});

test('invérifiable : isolé, retiré du dénominateur de l’exactitude seulement', () => {
  const l = bilan([r({}), r({ verdict: 'inverifiable', preuve: undefined, nom: true }), r({ verdict: 'prudence' })])['chatgpt · application · fixe'];
  assert.match(phrase(l), /^exactes 1\/2, .*prudences justifiées 1\/2, invérifiables 1, nom cité 1\/3/);
});

test('questions datées, questions fixes, application et API : jamais additionnées', () => {
  const b = bilan([r({}), r({ question: 'maintenant' }), r({ canal: 'api' })]);
  assert.deepEqual(Object.keys(b).sort(), ['chatgpt · api · fixe', 'chatgpt · application · datee', 'chatgpt · application · fixe']);
});

test('un verdict demande une preuve officielle, indépendante du guide', () => {
  assert.match(erreurs(r({ preuve: undefined }))[0], /annonce officielle/);
  assert.match(erreurs(r({ preuve: 'https://wheres.coffee/fr/be/liege/' }))[0], /indépendante/);
  assert.throws(() => bilan([r({ verdict: 'exacte' as never })]), /relevé 1 .*verdict/);
});

test('aucune question ne nomme le guide', () => {
  for (const q of Object.values(QUESTIONS)) assert.doesNotMatch(q.texte, /where/i);
});

test('le script refuse un dossier de relevés rangé dans le dépôt public', () => {
  assert.throws(() => execFileSync('npx', ['tsx', 'scripts/ops/reponses-ia.ts', 'docs'], { stdio: 'pipe' }), /hors du dépôt public/);
});
