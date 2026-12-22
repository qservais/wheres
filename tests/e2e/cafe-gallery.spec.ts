import { test, expect } from '@playwright/test';

// Kit V8 § 1 : galerie interactive + visionneuse accessible ; scanner absent sur ordinateur ; retour des sous-pages dans la barre.
const MANY = '/fr/belgique/liege/constantin-cafe-cathedrale/'; // plusieurs photos

test('galerie : chevrons et n/N, visionneuse au clic (flèches, vignettes, Échap, focus rendu)', async ({ page }) => {
  await page.goto(MANY);
  const g = page.locator('[data-gallery]');
  const n = await g.locator('[data-open]').count();
  test.skip(n < 2, 'moins de 2 photos en local');
  await expect(g.locator('[data-count]')).toHaveText(`1/${n}`);
  await g.getByRole('button', { name: 'Photo suivante' }).click();
  await expect(g.locator('[data-count]')).toHaveText(`2/${n}`);
  const opener = g.locator('[data-open="0"]');
  await opener.click();
  const lb = page.locator('[data-lightbox]');
  await expect(lb).toBeVisible();
  await expect(lb.locator('[data-lb-count]')).toHaveText(`1/${n}`);
  await page.keyboard.press('ArrowRight');
  await expect(lb.locator('[data-lb-count]')).toHaveText(`2/${n}`);
  await page.keyboard.press('ArrowLeft');
  await lb.getByRole('button', { name: `Photo ${n}` }).click();
  await expect(lb.locator('[data-lb-count]')).toHaveText(`${n}/${n}`);
  await page.keyboard.press('Escape');
  await expect(lb).toBeHidden();
  await expect(g.locator(`[data-open="${n - 1}"]`)).toBeFocused();
});

test('galerie : le premier média réserve sa place, pas de scroll horizontal de page', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 });
  await page.goto(MANY);
  const ratio = await page.locator('[data-photo] img').first().evaluate((i) => getComputedStyle(i).aspectRatio);
  expect(ratio).not.toBe('auto');
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
});

test('adresses : « Adresse sélectionnée », cartes de même hauteur', async ({ page }) => {
  await page.goto(MANY);
  await expect(page.getByText('Tu es ici')).toHaveCount(0);
  await expect(page.locator('.addr-card[aria-current="page"]')).toContainText('Adresse sélectionnée');
  const hs = await page.locator('.addr-card').evaluateAll((els) => els.map((e) => e.getBoundingClientRect().height));
  expect(new Set(hs.map(Math.round)).size).toBe(1);
});

test('rédaction : « Tu tiens cet établissement ? »', async ({ page }) => {
  await page.goto(MANY);
  await expect(page.getByText(/Tu tiens cet établissement/)).toBeVisible();
});

test.describe('connecté', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.beforeEach(async ({ context, baseURL }) => {
    await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  });

  test('scanner : visible sur mobile tactile, masqué sur ordinateur (souris)', async ({ page, browser }) => {
    await page.goto('/fr/passport/journal/');
    await expect(page.locator('header [data-scan-open]')).toBeVisible();
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 900 }, isMobile: false, hasTouch: false }); // pointeur fin, survol
    await ctx.addCookies(await page.context().cookies());
    const desk = await ctx.newPage();
    await desk.goto(new URL('/fr/passport/journal/', page.url()).href);
    await expect(desk.locator('[data-scan-open]:visible')).toHaveCount(0);
    // Le deep-link QR ouvre toujours la feuille de visite, sans scanner.
    await desk.goto(new URL(`${MANY}?scan=1`, page.url()).href);
    await expect(desk.locator('.sheet:popover-open')).toBeVisible();
    await ctx.close();
  });

  test('en-tête : une seule entrée Boutique, solde vers le portefeuille', async ({ page }) => {
    await page.goto('/fr/explore/');
    await expect(page.locator('header a[href="/fr/boutique/"]')).toHaveCount(1);
    await expect(page.locator('header [data-woffee-slot] a')).toHaveAttribute('href', '/fr/passport/portefeuille/');
  });

  test('sous-page : retour à gauche dans la barre du bas + navigation ; repli vers la page parente', async ({ page }) => {
    await page.goto('/fr/passport/journal/');
    const back = page.locator('.dock [data-context-back]');
    await expect(back).toHaveAttribute('href', '/fr/passport/');
    await expect(page.locator('.dock nav ul .tab')).toHaveCount(4);
    await page.goto('/fr/passport/');
    await page.goto('/fr/passport/journal/');
    await page.locator('.dock [data-context-back]').click();
    await expect(page).toHaveURL(/\/fr\/passport\/$/);
  });
});
