import { expect, it } from 'vitest';

// Le kit d'interface est la seule source des commandes (issue 208) : l'ancien bouton rectangulaire `.btn` et ses variantes
// (`.btn-cta`, `.btn-ink`, `.btn-ghost`…) ne reviennent pas. Une commande prend `.act`, `.act act-main`, `.act act-sm`,
// `.act act-danger` ou `.act-round` (docs/DESIGN-SYSTEM.md). Les noms composés (`like-btn`, `visit-btn`) et les variables `btn` ne sont pas visés.
const files = import.meta.glob('/src/**/*.{astro,css,ts}', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;

/** Fichiers autorisés à garder `.btn`, chacun avec sa raison. Vide : tout est migré. */
const EXCEPTIONS: Record<string, string> = {};

const SELECTOR = /(?<![\w-])\.btn(?![\w])/; // .btn, .btn-cta, :not(.btn)
const TOKEN = /\bclass(?:Name|List)?\b[^\n]*?[\s"'`]btn(?:-[\w-]+)?(?=[\s"'`])/; // class="btn btn-cta", className: 'btn'
const old = (line: string) => SELECTOR.test(line) || TOKEN.test(line);

it('le contrôle reconnaît l’ancien bouton et laisse passer le kit', () => {
  for (const s of ['<a class="btn btn-cta" href="/">', '<button class="path btn">', '.row .btn:not(.btn-cta) { color: red; }', "{ className: 'btn btn-ink' }", 'a:not(.btn, .act)'])
    expect(old(s), s).toBe(true);
  for (const s of ['<a class="act act-main" href="/">', '<button class="like-btn">', '.give-btn { justify-self: start; }', 'const btn = form.querySelector("button")!; btn.disabled = true;', "btn.classList.add('pop')"])
    expect(old(s), s).toBe(false);
});

it('aucune classe .btn dans src/ : le kit est la seule source des commandes', () => {
  expect(Object.keys(files).length).toBeGreaterThan(100);
  const found = Object.entries(files).filter(([file]) => !(file in EXCEPTIONS))
    .flatMap(([file, text]) => text.split('\n').flatMap((line, i) => (old(line) ? [`${file}:${i + 1} ${line.trim().slice(0, 120)}`] : [])));
  expect(found).toEqual([]);
});
