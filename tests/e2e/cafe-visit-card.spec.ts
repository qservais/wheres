import { test, expect, type Page } from '@playwright/test';

// Fiche café, bloc « Mon passage ici ». Règle : un seul CTA de visite visible à la fois. Il vit dans le bloc ;
// la barre fixe (mobile) n'en montre le miroir que quand le CTA du bloc est hors écran. Desktop : pas de barre.
const FICHE = '/fr/belgique/liege/8grams-store/';
const MAIN = /J'y suis allé|J'y suis retourné|Confirmer sur place|Tamponner mon passeport/;

const visibleMain = (page: Page) => page.locator('a:visible, button:visible').filter({ hasText: MAIN });
const barMain = (page: Page) => page.locator('[data-tabbar] .tabbar').locator('a:visible, button:visible').filter({ hasText: MAIN });
/** CTA de visite réellement à l'écran (dans la fenêtre, ni caché, ni transparent). */
const onScreen = (page: Page) => page.evaluate((src) => [...document.querySelectorAll<HTMLElement>('a, button')].filter((el) => {
  const r = el.getBoundingClientRect(), cs = getComputedStyle(el);
  const faded = el.closest<HTMLElement>('.tabbar') && getComputedStyle(el.closest<HTMLElement>('.tabbar')!).visibility === 'hidden';
  return new RegExp(src).test(el.textContent ?? '') && r.height > 0 && r.bottom > 0 && r.top < innerHeight && cs.visibility !== 'hidden' && !faded;
}).length, MAIN.source);

async function oneCta(page: Page) {
  for (const y of [0, 400, 800, 1600, 99999]) {
    await page.evaluate((v) => scrollTo(0, v), y);
    await page.waitForTimeout(350); // fondu de la barre
    expect(await onScreen(page), `défilement ${y}`).toBeLessThanOrEqual(1);
  }
  await page.locator('.passage [data-inline-cta]').scrollIntoViewIfNeeded();
  await expect(page.locator('[data-cafe-actions]')).toHaveAttribute('data-inline-cta', 'in');
  await expect(barMain(page)).toHaveCount(0);
  await page.evaluate(() => scrollTo(0, document.body.scrollHeight));
  await expect(page.locator('[data-cafe-actions]')).toHaveAttribute('data-inline-cta', 'out');
  await page.mouse.wheel(0, -40); // la barre se rouvre en remontant un peu
  await expect(barMain(page)).toHaveCount(1);
  await page.waitForTimeout(350);
  expect(await onScreen(page)).toBe(1);
}

test('invité : CTA « J’y suis allé » vers la connexion avec retour, un seul visible', async ({ page }) => {
  await page.goto(FICHE);
  const card = page.locator('.passage');
  await expect(card.getByRole('heading', { name: 'Mon passage ici' })).toBeVisible();
  await expect(card.getByRole('link', { name: "J'y suis allé" })).toHaveAttribute('href', `/fr/connexion/?next=${encodeURIComponent(FICHE)}`);
  await oneCta(page);
  // Mascotte 60–84 px contenue dans le bloc ; titre 20–24 px.
  const [c, m] = await Promise.all([card.boundingBox(), card.locator('.p-mascot .wc-mascot:visible').boundingBox()]);
  expect(m!.x + m!.width).toBeLessThanOrEqual(c!.x + c!.width);
  expect(m!.width).toBeGreaterThanOrEqual(60);
  expect(m!.width).toBeLessThanOrEqual(84);
  const fs = await card.locator('h2').evaluate((h) => parseFloat(getComputedStyle(h).fontSize));
  expect(fs).toBeGreaterThanOrEqual(20);
  expect(fs).toBeLessThanOrEqual(24);
});

test('desktop : CTA dans le panneau, pas de barre fixe', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 900 });
  await page.goto(FICHE);
  await expect(page.locator('[data-tabbar] .tabbar')).toBeHidden();
  await expect(visibleMain(page)).toHaveCount(1);
  const [side, main] = await Promise.all([page.locator('[data-side]').boundingBox(), page.locator('h1').boundingBox()]);
  expect(side!.x).toBeGreaterThan(main!.x + main!.width / 2); // aside à droite du titre
});

test('« Y aller » et « À visiter » côte à côte ; la ligne Itinéraire ouvre le même menu', async ({ page }) => {
  await page.goto(FICHE);
  const go = page.getByRole('button', { name: 'Y aller' });
  const fav = page.locator('.duo').getByRole('link', { name: 'À visiter' });
  const [a, b] = await Promise.all([go.boundingBox(), fav.boundingBox()]);
  expect(Math.abs(a!.y - b!.y)).toBeLessThan(2);
  await page.getByRole('button', { name: /Itinéraire/ }).click();
  await expect(page.locator('.go-there-menu')).toBeVisible();
});

// Comptes locaux @example.test : cookies de session signés dans CARD_COOKIE_NEW (jamais visité) et CARD_COOKIE_VISITED.
for (const [who, env] of [['jamais visité', 'CARD_COOKIE_NEW'], ['déjà visité', 'CARD_COOKIE_VISITED']] as const) {
  test.describe(who, () => {
    const cookie = process.env[env];
    test.skip(!cookie, `${env} absent : pas de session locale`);
    test.beforeEach(async ({ context, baseURL }) => {
      await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
    });
    test('état en texte, mascotte, une seule progression, un seul CTA, « Voir mon carnet »', async ({ page }) => {
      await page.goto(FICHE);
      const card = page.locator('.passage');
      await expect(card.locator('.p-status:visible')).toHaveCount(1);
      if (who === 'jamais visité') await expect(card.locator('.p-status:visible')).toHaveText('Pas encore visité');
      await expect(card.locator('.p-mascot .wc-mascot:visible')).toHaveAttribute('data-wc-mascot', who === 'déjà visité' ? 'stamp' : 'discover');
      await expect(page.locator('progress:visible')).toHaveCount(1);
      await expect(card.getByRole('link', { name: /Voir mon carnet/ })).toHaveAttribute('href', '/fr/passport/');
      await oneCta(page);
    });
    test('feuille de visite : deux parcours ; refus de position → proposition de visite déclarée, rien envoyé', async ({ page }) => {
      await page.goto(FICHE);
      const go = page.locator('.passage .visit-btn.go');
      test.skip(!(await go.isVisible()), 'visite du jour déjà consignée');
      const posts: string[] = [];
      page.on('request', (r) => { if (r.method() === 'POST' && r.url().includes('/api/visits')) posts.push(r.url()); });
      await go.click();
      const sheet = page.locator('.sheet:popover-open');
      await expect(sheet.getByRole('button', { name: /Confirmer sur place/ })).toBeVisible();
      await expect(sheet.getByRole('button', { name: /Ajouter au carnet/ })).toBeVisible();
      await sheet.getByRole('button', { name: /Confirmer sur place/ }).click(); // pas de permission : refus
      await expect(sheet.locator('[data-status]')).toContainText('ajouter au carnet comme visite déclarée');
      expect(posts).toHaveLength(0);
    });
  });
}
