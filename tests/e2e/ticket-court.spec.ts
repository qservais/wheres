import { test, expect, type Page } from '@playwright/test';

// Prototype de l'issue 151 (dev seulement) : « Comme la dernière fois ? » sur un ticket de passage plus court.
// Journal fictif, aucun formulaire : chaque geste est un lien. Le calcul du rappel est prouvé dans tests/unit/ticket-court.test.ts.
const URL = '/fr/dev/ticket/';
const drink = (page: Page) => page.locator('[data-drink-state]');
const total = (page: Page) => page.locator('#ticket [data-ticket-total]');
// Après un choix, la zone de la boisson n'écoute pas pendant une demi-seconde (second toucher au même endroit).
const ARME = 600;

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
  // Deux propositions, rien de choisi d'avance, aucun formulaire sur le ticket court (le ticket actuel, lui, est montré figé).
  await expect(drink(page).getByRole('link')).toHaveText(['Un espresso', 'Autre boisson']);
  await expect(page.locator('main form')).toHaveCount(0);
  await page.goto(`${URL}?vue=actuel`);
  await expect(page.locator('main form')).toHaveCount(2); // la boisson, puis la note et la photo
  await expect(page.locator('main [inert] form')).toHaveCount(2);
});

test('reprise en un geste, double toucher, correction, retour arrière, rangement et réouverture : l’état ne vit que dans l’adresse', async ({ page }) => {
  await page.goto(URL);
  await expect(total(page)).toHaveText('30');
  await drink(page).getByRole('link', { name: 'Un espresso' }).dblclick();
  await expect(drink(page)).toContainText('Noté pour ce passage : Espresso.');
  await expect(drink(page)).toHaveAttribute('data-drink-state', 'chosen');
  await expect(total(page)).toHaveText('30');
  // Correction : toutes les boissons, aucune présélectionnée.
  await page.waitForTimeout(ARME);
  await drink(page).getByRole('link', { name: 'Modifier' }).click();
  await expect(drink(page)).toHaveAttribute('data-drink-state', 'pills');
  await expect(drink(page).getByRole('link')).toHaveCount(9);
  await page.waitForTimeout(ARME);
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

// La zone se redessine sous le doigt : le second toucher, au même endroit, ne doit pas choisir à la place du membre.
for (const [depart, geste, etat] of [['', 'Autre boisson', 'pills'], ['cas=premier', 'Noter ma boisson', 'pills'], ['bu=espresso', 'Modifier', 'pills'], ['autre=1', 'Cappuccino', 'chosen']] as const) {
  test(`second toucher au même endroit après « ${geste} » : rien de plus n’est choisi`, async ({ page }) => {
    await page.goto(`${URL}?${depart}#ticket`); // le ticket en haut de l'écran, comme après chaque geste : les pastilles se superposent
    await page.waitForTimeout(900); // à l'ouverture, la zone met 770 ms à se dévoiler (.45 + .32 s) : avant, le toucher tombe sur le papier
    const link = drink(page).getByRole('link', { name: geste });
    const b = (await link.boundingBox())!, x = b.x + b.width / 2, y = b.y + b.height / 2;
    await page.mouse.click(x, y);
    await expect(drink(page)).toHaveAttribute('data-drink-state', etat);
    const url = page.url();
    await page.mouse.click(x, y);
    await page.waitForTimeout(400);
    expect(page.url()).toBe(url);
    await expect(drink(page)).toHaveAttribute('data-drink-state', etat);
    // Passé ce court délai, la zone répond de nouveau.
    await page.waitForTimeout(ARME);
    await drink(page).getByRole('link').first().click();
    await expect(page).not.toHaveURL(url);
  });
}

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
