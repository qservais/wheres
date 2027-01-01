import { test, expect } from '@playwright/test';

// Un seul vocabulaire (CLAUDE.md, Règles) : passeport, tampon, visite notée, sticker. Les anciens mots ne reviennent pas dans un texte rendu.
const OLD = /\bcarnets?\b|\btimbres?\b|\bbadges?\b|consign/i;
/** Phrases exactes des maquettes de l'Accueil (Quentin, 30/12/2026) : « carnet » n'est admis que là. */
const MAQUETTES = ['Dans ton', 'carnet', 'Découvrir le carnet', 'Une première adresse pour ton carnet.', 'Tes autres villes restent dans ton carnet.'];
const L = '/fr/belgique/liege/';
const PAGES = ['/fr/', L, '/fr/explore/', '/fr/carte/', '/fr/boutique/', '/fr/classement/', '/fr/connexion/', '/fr/passport/', '/fr/methode/', '/fr/methode/horaires/',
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
    expect(texts.filter((t) => OLD.test(t) && !(path === '/fr/' && MAQUETTES.includes(t.trim()))).map((t) => t.trim().slice(0, 120))).toEqual([]);
  });
}
