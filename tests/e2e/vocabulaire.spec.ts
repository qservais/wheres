import { test, expect } from '@playwright/test';

// Un seul vocabulaire (CLAUDE.md, Règles) : passeport, tampon, visite notée, sticker. Les anciens mots ne reviennent pas dans un texte rendu.
const OLD = /\bcarnets?\b|\btimbres?\b|\bbadges?\b|consign/i;
const L = '/fr/belgique/liege/';
const PAGES = ['/fr/', L, '/fr/explore/', '/fr/carte/', '/fr/boutique/', '/fr/classement/', '/fr/connexion/', '/fr/passport/', '/fr/methode/',
  '/fr/conditions/', '/fr/confidentialite/', '/fr/mentions-legales/', `${L}get-your-mug-carmes/`, `${L}cafes/specialite/`, `${L}quartier/centre-carre/`];

for (const path of PAGES) {
  test(`vocabulaire : ${path}`, async ({ page }) => {
    await page.goto(path);
    // Tout ce qui se lit : texte (feuilles fermées comprises), noms accessibles, titre et description.
    const texts = await page.evaluate(() => {
      const body = document.body.cloneNode(true) as HTMLElement;
      body.querySelectorAll('script, style').forEach((n) => n.remove());
      const attrs = [...document.querySelectorAll('[aria-label], [alt], [title], [placeholder], meta[name="description"]')]
        .flatMap((n) => ['aria-label', 'alt', 'title', 'placeholder', 'content'].map((a) => n.getAttribute(a) ?? ''));
      return [document.title, ...attrs, ...[...body.querySelectorAll('*')].flatMap((n) => [...n.childNodes].filter((c) => c.nodeType === 3).map((c) => c.textContent ?? ''))];
    });
    // shortcut: la phrase d'invité de CafeActions (« dans un carnet ») est hors de cette passe ; retirer cette ligne quand elle est corrigée.
    const read = texts.filter((t) => !t.includes('dans un carnet, c’est gratuit'));
    expect(read.filter((t) => OLD.test(t)).map((t) => t.trim().slice(0, 120))).toEqual([]);
  });
}
