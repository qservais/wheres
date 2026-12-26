import { test, expect, type Page } from '@playwright/test';

// Prototype de l'issue 151 (dev seulement) : « Comme la dernière fois ? » sur un ticket de passage plus court.
// Journal fictif, aucun formulaire : chaque geste est un lien. Le calcul du rappel est prouvé dans tests/unit/ticket-court.test.ts.
const URL = '/fr/dev/ticket/';
const drink = (page: Page) => page.locator('[data-drink-state]');
const total = (page: Page) => page.locator('#ticket [data-ticket-total]');

test('un rappel seulement pour le même compte à la même adresse', async ({ page }) => {
  for (const cas of ['premier', 'sans-boisson', 'autre-adresse', 'autre-compte']) {
    await page.goto(`${URL}?cas=${cas}`);
    await expect(drink(page), cas).toHaveAttribute('data-drink-state', 'none');
    await expect(page.locator('#ticket'), cas).not.toContainText('La dernière fois');
    await expect(page.locator('#ticket').getByRole('link', { name: 'Noter ma boisson' }), cas).toBeVisible();
  }
  await page.goto(URL);
  await expect(drink(page)).toHaveAttribute('data-drink-state', 'recall');
  await expect(drink(page)).toContainText('La dernière fois, tu avais pris un espresso. Et aujourd’hui ?');
  // Deux propositions, rien de choisi d'avance, aucun formulaire dans la page du prototype.
  await expect(drink(page).getByRole('link')).toHaveText(['Un espresso', 'Autre boisson']);
  await expect(page.locator('main form')).toHaveCount(0);
});

test('reprise en un geste, double toucher, correction, retour arrière, rangement et réouverture : un seul passage, un seul gain', async ({ page }) => {
  await page.goto(URL);
  await expect(total(page)).toHaveText('30');
  await drink(page).getByRole('link', { name: 'Un espresso' }).dblclick();
  await expect(drink(page)).toContainText('Noté pour ce passage : Espresso.');
  await expect(total(page)).toHaveText('30');
  // Correction : toutes les boissons, aucune présélectionnée.
  await drink(page).getByRole('link', { name: 'Modifier' }).click();
  await expect(drink(page)).toHaveAttribute('data-drink-state', 'pills');
  await expect(drink(page).getByRole('link')).toHaveCount(9);
  await expect(drink(page).locator('[aria-pressed="true"], [aria-current]')).toHaveCount(0);
  await drink(page).getByRole('link', { name: 'Cappuccino' }).click();
  await expect(drink(page)).toContainText('Noté pour ce passage : Cappuccino.');
  await page.goBack();
  await expect(drink(page)).toHaveAttribute('data-drink-state', 'pills');
  await page.goForward();
  await expect(drink(page)).toContainText('Cappuccino');
  await page.getByRole('link', { name: 'Ranger le ticket' }).click();
  await expect(page.locator('[data-ranged]')).toBeVisible();
  await expect(page.locator('[data-ticket-total]')).toHaveCount(0);
  await page.getByRole('link', { name: 'Rouvrir le ticket' }).click();
  await expect(drink(page)).toContainText('Noté pour ce passage : Cappuccino.');
  await expect(total(page)).toHaveText('30');
});

test('abandon : ranger sans répondre ne choisit rien', async ({ page }) => {
  await page.goto(URL);
  await page.getByRole('link', { name: 'Ranger le ticket' }).click();
  await expect(page.locator('[data-ranged]')).toBeVisible();
  await page.getByRole('link', { name: 'Rouvrir le ticket' }).click();
  await expect(drink(page)).toHaveAttribute('data-drink-state', 'recall');
  await page.goto(`${URL}?autre=1`);
  await page.getByRole('link', { name: 'Ranger le ticket' }).click();
  await page.getByRole('link', { name: 'Rouvrir le ticket' }).click();
  await expect(drink(page)).toHaveAttribute('data-drink-state', 'recall');
});

// Texte à 135 % : le plus grand que l'app applique. 320 px : un iPhone en « Zoom de l'écran ».
for (const [width, height, text] of [[320, 568, '100%'], [320, 568, '135%'], [390, 844, '135%']] as const) {
  test(`${width} px, texte à ${text} : le résultat se lit et « Ranger le ticket » se touche sans défiler, tampon ou non`, async ({ page }) => {
    await page.setViewportSize({ width, height });
    await page.emulateMedia({ reducedMotion: 'reduce' });
    const size = async (q: string) => {
      await page.goto(`${URL}?${q}`);
      await page.evaluate((f) => { document.documentElement.style.fontSize = f; }, text);
      // Le ticket actuel, figé ici pour la comparaison, n'est pas jugé par ce test.
      if (!q.includes('vue=actuel')) expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), `${q} : défilement horizontal`).toBeLessThanOrEqual(0);
      return page.locator('#ticket, [data-actuel] .ticket').first().evaluate((el) => el.getBoundingClientRect().height);
    };
    for (const cas of ['retour', 'premier']) for (const statut of ['confirmed', 'declared', 'far']) {
      const q = `cas=${cas}&statut=${statut}`;
      const court = await size(q);
      await expect(page.locator('#ticket h2'), q).toBeVisible();
      // Le ticket en haut de l'écran : le bouton est entier, et rien (barre du bas, grain) ne le recouvre.
      const hit = await page.locator('#ticket').evaluate((t) => {
        t.scrollIntoView({ block: 'start' });
        const close = t.querySelector('[data-ticket-close]')!, r = close.getBoundingClientRect();
        return { bottom: r.bottom, vh: innerHeight, h: r.height, on: close.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)) };
      });
      expect(hit.h, q).toBeGreaterThanOrEqual(44);
      expect(hit.bottom, q).toBeLessThanOrEqual(hit.vh);
      expect(hit.on, `${q} : bouton recouvert`).toBe(true);
      expect(court, `${q} : plus court que le ticket actuel`).toBeLessThan(await size(`${q}&vue=actuel`));
    }
  });
}
