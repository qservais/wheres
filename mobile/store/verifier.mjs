#!/usr/bin/env node
// Contrôle des fiches avant de les coller : longueurs maximales des stores, format des mots-clés, URL qui correspondent à une page du site.
// Usage, depuis la racine du dépôt : node mobile/store/verifier.mjs (code de sortie 1 si une limite est dépassée).
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const HERE = fileURLToPath(new URL('./', import.meta.url));
const PAGES = fileURLToPath(new URL('../../src/pages/', import.meta.url));
const LIMITS = {
  'name.txt': 30, 'subtitle.txt': 30, 'promotional_text.txt': 170, 'description.txt': 4000, 'keywords.txt': 100, 'release_notes.txt': 4000,
  'title.txt': 30, 'short_description.txt': 80, 'full_description.txt': 4000,
};
const URLS = ['support_url.txt', 'marketing_url.txt', 'privacy_url.txt'];
const read = (p) => readFileSync(HERE + p, 'utf8').trim();
const len = (s) => [...s].length; // en caractères, pas en octets
let bad = 0;
const row = (file, n, max, note = '') => {
  const ok = n <= max && !note;
  if (!ok) bad++;
  console.log(`${ok ? 'ok   ' : 'ÉCHEC'}  ${file.padEnd(28)} ${String(n).padStart(4)} / ${max}  ${note}`);
};

for (const lang of ['fr', 'en']) {
  for (const [f, max] of Object.entries(LIMITS)) {
    const s = read(`${lang}/${f}`);
    row(`${lang}/${f}`, len(s), max, f === 'keywords.txt' && /,\s|\s,|\n/.test(s) ? 'espace autour d’une virgule' : '');
  }
  for (const f of URLS) {
    const u = new URL(read(`${lang}/${f}`));
    // /fr/x/ → src/pages/[lang]/x.astro ; /fr/ → src/pages/[lang]/index.astro. Le site impose la barre finale (trailingSlash: 'always').
    const [l, ...rest] = u.pathname.split('/').filter(Boolean);
    const page = `${PAGES}[lang]/${rest.join('/') || 'index'}.astro`;
    const ok = u.origin === 'https://wheres.coffee' && l === 'fr' && u.pathname.endsWith('/') && existsSync(page);
    if (!ok) bad++;
    console.log(`${ok ? 'ok   ' : 'ÉCHEC'}  ${`${lang}/${f}`.padEnd(28)} ${u.href}`);
  }
}
// Notes de revue Apple : le premier bloc de code de revue-apple.md, 4000 caractères au plus.
const notes = read('revue-apple.md').match(/```text\n([\s\S]*?)```/)?.[1].trim() ?? '';
row('revue-apple.md (notes)', len(notes), 4000, notes ? '' : 'bloc introuvable');
process.exit(bad ? 1 : 0);
