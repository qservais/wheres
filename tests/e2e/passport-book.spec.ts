import { test, expect, type Page } from '@playwright/test';

// Le passeport est privé : il faut une session locale (cookie Better Auth signé) dans PASSPORT_COOKIE.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale pour le passeport');

test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
});

const tabs = (page: Page) => page.getByRole('navigation', { name: 'Intercalaires du passeport' }).getByRole('link');
const current = (page: Page) => page.locator('[data-sheet].is-current');

/** Glisser horizontal sur la page courante : de 85 % à `to` de sa largeur, en plusieurs pas. */
async function drag(page: Page, to: number, opts: { release?: boolean; steps?: number } = {}) {
  const box = (await page.locator('[data-stack]').boundingBox())!;
  const y = box.y + Math.min(box.height / 2, 200);
  await page.mouse.move(box.x + box.width * 0.85, y);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * to, y, { steps: opts.steps ?? 12 });
  if (opts.release !== false) await page.mouse.up();
}

test('l’intercalaire « Stickers » ouvre la page des stickers', async ({ page }) => {
  await page.goto('/fr/passport/');
  await expect(page.locator('#stickers')).toBeHidden();
  await tabs(page).filter({ hasText: 'Stickers' }).click();
  await expect(page.locator('#stickers')).toBeVisible();
  await expect(tabs(page).filter({ hasText: 'Stickers' })).toHaveAttribute('aria-current', 'true');
});

test('un glisser de droite à gauche tourne une page', async ({ page }) => {
  await page.goto('/fr/passport/');
  await expect(tabs(page).nth(0)).toHaveAttribute('aria-current', 'true');
  await drag(page, 0.1);
  await expect(tabs(page).nth(1)).toHaveAttribute('aria-current', 'true');
  await expect(tabs(page).nth(0)).not.toHaveAttribute('aria-current');
  // Retour en arrière : de gauche à droite.
  const box = (await page.locator('[data-stack]').boundingBox())!;
  await page.mouse.move(box.x + box.width * 0.15, box.y + 150);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.9, box.y + 150, { steps: 12 });
  await page.mouse.up();
  await expect(tabs(page).nth(0)).toHaveAttribute('aria-current', 'true');
});

test('geste interrompu à mi-course : la page revient à sa place, rien ne reste plié', async ({ page }) => {
  await page.goto('/fr/passport/');
  await drag(page, 0.65, { steps: 30 }); // ~20 % de course, lentement
  await expect(tabs(page).nth(0)).toHaveAttribute('aria-current', 'true');
  await expect(page.locator('[data-band]')).toHaveCount(0);
  await expect(current(page)).toBeVisible();
  expect(await current(page).evaluate((el) => getComputedStyle(el).transform)).toBe('none');
});

test('le défilement vertical n’est pas capturé', async ({ page }) => {
  await page.goto('/fr/passport/');
  expect(await page.locator('[data-stack]').evaluate((el) => getComputedStyle(el).touchAction)).toBe('pan-y');
  const box = (await page.locator('[data-stack]').boundingBox())!;
  await page.mouse.move(box.x + box.width / 2, box.y + 300);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width / 2 - 10, box.y + 60, { steps: 10 });
  await page.mouse.up();
  await expect(tabs(page).nth(0)).toHaveAttribute('aria-current', 'true');
});

test('plus de compteur « 1/6 »', async ({ page }) => {
  await page.goto('/fr/passport/');
  await expect(page.locator('body')).not.toContainText(/\b1\s?\/\s?[67]\b/);
  await expect(page.locator('[data-count]')).toHaveCount(0);
});

test.describe('mouvement réduit', () => {
  test.use({ reducedMotion: 'reduce' });

  test('aucune transformation 3D, les intercalaires mènent à la bonne page', async ({ page }) => {
    await page.goto('/fr/passport/');
    expect(await current(page).evaluate((el) => getComputedStyle(el).transform)).toBe('none');
    await drag(page, 0.4, { release: false });
    await expect(page.locator('[data-band]')).toHaveCount(0);
    expect(await current(page).evaluate((el) => getComputedStyle(el).transform)).toBe('none');
    await page.mouse.up();
    await expect(tabs(page).nth(1)).toHaveAttribute('aria-current', 'true');
    await tabs(page).filter({ hasText: 'Woffees' }).click();
    await expect(page.locator('#releve')).toBeVisible();
    expect(await current(page).evaluate((el) => getComputedStyle(el).transform)).toBe('none');
  });
});

test.describe('sans JavaScript', () => {
  test.use({ javaScriptEnabled: false });

  test('pile verticale lisible, intercalaires en ancres', async ({ page }) => {
    await page.goto('/fr/passport/');
    const ids = await tabs(page).evaluateAll((as) => as.map((a) => a.getAttribute('href')));
    expect(ids).toEqual(['#couverture', '#identite', '#stickers', '#visas', '#historique', '#releve', '#planche']);
    for (const id of ids) await expect(page.locator(id!)).toBeVisible();
    await tabs(page).filter({ hasText: 'Woffees' }).click();
    await expect(page).toHaveURL(/#releve$/);
    await expect(page.locator('#releve')).toBeInViewport();
  });
});

test.describe('harmonisation : visas, identité, journal', () => {
  test('intercalaire ouvert : aria-current et souligné (pas la couleur seule)', async ({ page }) => {
    await page.goto('/fr/passport/#visas');
    const tab = tabs(page).filter({ hasText: 'Visas' });
    await expect(tab).toHaveAttribute('aria-current', 'true');
    expect(await tab.evaluate((el) => getComputedStyle(el).textDecorationLine)).toContain('underline');
  });

  test('visa : cachet du kit, vraie progression, plus de « W? » ni de titre répété', async ({ page }) => {
    await page.goto('/fr/passport/#visas');
    const visa = page.locator('.visa').first();
    await expect(visa.locator('img.visa-stamp')).toHaveAttribute('src', /\/brand\/stamps\/visa-/);
    await expect(visa.locator('progress')).toHaveCount(1);
    await expect(visa.getByRole('link', { name: /^Explorer / })).toBeVisible();
    await expect(page.locator('#visas .next')).toHaveCount(0);
  });

  test('identité : cachet membre, plus de « VALIDÉ », actions profil et collection', async ({ page }) => {
    await page.goto('/fr/passport/#identite');
    await expect(page.locator('#identite')).not.toContainText('VALIDÉ');
    await expect(page.locator('#identite .id-seal svg')).toHaveCount(1);
    await expect(page.locator('#identite').getByRole('link', { name: /Modifier mon profil/ })).toHaveAttribute('href', '/fr/profil/');
    await expect(page.locator('#identite').getByRole('link', { name: /Voir ma collection/ })).toHaveAttribute('href', '#planche');
  });

  test('journal : cadres du kit, dates en <time>, date inconnue sans datetime', async ({ page }) => {
    await page.goto('/fr/passport/#historique');
    const stamps = page.locator('#historique .vstamp');
    const n = await stamps.count();
    test.skip(n === 0, 'compte sans visite');
    for (let i = 0; i < n; i++) {
      const s = stamps.nth(i);
      await expect(s.locator('img')).toHaveAttribute('src', /\/brand\/stamps\/(0\d|10|1[12])-[a-z-]+\.svg$/);
      if (await s.locator('time').count()) await expect(s.locator('time')).toHaveAttribute('datetime', /^\d{4}-\d{2}(-\d{2})?$/);
      else await expect(s).toHaveText(/DATE\s+INCONNUE/);
      expect(parseFloat(await s.locator('.vdate span').last().evaluate((el) => getComputedStyle(el).fontSize))).toBeGreaterThanOrEqual(14);
    }
  });
});
