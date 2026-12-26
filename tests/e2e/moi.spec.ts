import { test, expect, type Page } from '@playwright/test';

// Moi (issue 136) : trois compteurs, trois vues (?onglet=), une seule à la fois. Sans JS, ce sont des liens.
const as = (page: Page, cookie: string, baseURL: string) => page.context().addCookies([{ name: '__Secure-better-auth.session_token', value: cookie, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
const tab = (page: Page, name: string) => page.getByRole('navigation', { name: 'Mon espace' }).getByRole('link', { name });
const wide = (page: Page) => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
const row = (page: Page, name: RegExp) => page.locator('main a.action-row', { hasText: name });

test.describe('membre', () => {
  test.beforeEach(async ({ page, baseURL }) => {
    test.skip(!process.env.PASSPORT_COOKIE, 'PASSPORT_COOKIE absent');
    await as(page, process.env.PASSPORT_COOKIE!, baseURL!);
  });

  test('390 × 844 : deux rangées de stickers et un passage entier au-dessus de la barre', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    await page.goto('/fr/profil/');
    const bar = (await page.locator('.dock .tabbar').boundingBox())!.y, pass = (await page.locator('.last li').first().boundingBox())!;
    const n = await page.locator('.stickers li').count();
    expect(n).toBeGreaterThan(0);
    expect(n).toBeLessThanOrEqual(8);
    expect(new Set(await page.locator('.stickers li').evaluateAll((l) => l.map((e) => Math.round(e.getBoundingClientRect().top)))).size).toBe(Math.ceil(n / 4)); // quatre par rangée
    expect(pass.y + pass.height).toBeLessThanOrEqual(bar);
    await expect(page.locator('.last li')).toHaveCount(2);
  });

  test('compteurs et vues mènent au bon contenu ; le retour garde la vue', async ({ page }) => {
    await page.goto('/fr/profil/');
    const stats = page.locator('.stats a');
    expect(await stats.evaluateAll((l) => l.map((a) => a.getAttribute('href')))).toEqual(['/fr/passport/journal/', '/fr/passport/journal/?vue=cafes', '/fr/passport/planche/']);
    await expect(tab(page, 'Aperçu')).toHaveAttribute('aria-current', 'page');
    await tab(page, 'Adresses').click();
    await expect(page).toHaveURL(/onglet=adresses$/);
    await expect(tab(page, 'Adresses')).toHaveAttribute('aria-current', 'page');
    await expect(page.locator('main .stickers:visible')).toHaveCount(0);
    for (const n of [/Mes cafés visités/, /À visiter/, /Mes villes/]) await expect(row(page, n)).toBeVisible();
    await tab(page, 'Club').click();
    await expect(page).toHaveURL(/onglet=club$/);
    for (const n of [/Mes amis/, /Classement/, /Mes contributions/, /Mes woffees/, /Boutique/]) await expect(row(page, n)).toBeVisible();
    await row(page, /Classement/).click();
    await expect(page).toHaveURL(/classement/);
    await page.goBack();
    await expect(page).toHaveURL(/onglet=club$/);
    await expect(row(page, /Boutique/)).toBeVisible();
  });

  for (const [width, text] of [[320, '100%'], [320, '135%'], [390, '135%']] as const) test(`${width} px, texte à ${text} : rien ne déborde, libellés entiers, cibles d’au moins 44 px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    for (const q of ['', '?onglet=adresses', '?onglet=club']) {
      await page.goto(`/fr/profil/${q}`);
      await page.addStyleTag({ content: `html { font-size: ${text} }` });
      expect(await wide(page), q).toBeLessThanOrEqual(0);
      for (const a of await page.locator('main .seg a').all()) {
        expect((await a.boundingBox())!.height).toBeGreaterThanOrEqual(44);
        expect(await a.evaluate((e) => e.scrollWidth - e.clientWidth), await a.innerText()).toBeLessThanOrEqual(0);
      }
      expect(await page.locator('.stats div').evaluateAll((l) => l.every((e) => e.scrollWidth <= e.clientWidth))).toBe(true);
    }
  });
});

test('nouveau compte : une invitation, pas de grand vide', async ({ page, baseURL }) => {
  test.skip(!process.env.YEAR_EMPTY_COOKIE, 'YEAR_EMPTY_COOKIE absent');
  await as(page, process.env.YEAR_EMPTY_COOKIE!, baseURL!);
  await page.goto('/fr/profil/');
  await expect(page.locator('main').getByText('Aucun passage pour l’instant.')).toBeVisible();
  await expect(page.getByRole('navigation', { name: 'Mon espace' }).getByRole('link')).toHaveText(['Aperçu', 'Adresses', 'Club']);
  await expect(page.locator('main .last')).toHaveCount(0);
  expect(await wide(page)).toBeLessThanOrEqual(0);
});
