import { test, expect, type Page } from '@playwright/test';

// Fiche café, carte « Mon passage ici ». Règle : l'action principale de visite vit SEULEMENT dans la barre fixe
// ([data-tabbar]) ; la carte montre l'état, jamais le même bouton.
const FICHE = '/fr/belgique/liege/8grams-store/';
const MAIN = /J'y suis allé|J'y suis retourné|Confirmer sur place|Tamponner mon passeport/;

async function mainActionOnlyInBar(page: Page) {
  const all = page.locator('a:visible, button:visible').filter({ hasText: MAIN });
  await expect(all).toHaveCount(1);
  await expect(page.locator('[data-tabbar]').locator('a:visible, button:visible').filter({ hasText: MAIN })).toHaveCount(1);
  await expect(page.locator('.passage').locator('a, button').filter({ hasText: MAIN })).toHaveCount(0);
}

test('invité : « Créer mon passeport » vers la connexion avec retour, action principale seulement dans la barre', async ({ page }) => {
  await page.goto(FICHE);
  const card = page.locator('.passage');
  await expect(card.getByRole('heading', { name: 'Mon passage ici' })).toBeVisible();
  const cta = card.getByRole('link', { name: 'Créer mon passeport' });
  await expect(cta).toHaveAttribute('href', `/fr/connexion/?next=${encodeURIComponent(FICHE)}`);
  await mainActionOnlyInBar(page);
  // Mascotte contenue dans la carte : aucun débordement.
  const [c, m] = await Promise.all([card.boundingBox(), card.locator('.p-mascot img').boundingBox()]);
  expect(m!.x + m!.width).toBeLessThanOrEqual(c!.x + c!.width);
  expect(m!.y).toBeGreaterThanOrEqual(c!.y);
  expect(m!.width).toBeGreaterThanOrEqual(92);
  expect(m!.width).toBeLessThanOrEqual(124);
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
    test('état, mascotte, une seule barre de progression, action principale seulement dans la barre', async ({ page }) => {
      await page.goto(FICHE);
      const card = page.locator('.passage');
      await expect(card.locator('.status-chip:visible')).toHaveCount(1);
      await expect(card.locator('.p-mascot img:visible')).toHaveAttribute('src', who === 'déjà visité' ? /07-check-in/ : /17-lookout/);
      await expect(page.locator('progress:visible')).toHaveCount(1);
      await expect(card.getByRole('link', { name: /Mon passeport/ })).toHaveAttribute('href', '/fr/passport/');
      await mainActionOnlyInBar(page);
      if (who === 'déjà visité') await expect(page.locator('[data-tabbar]').getByRole('button', { name: "J'y suis retourné" })).toBeVisible();
    });
  });
}
