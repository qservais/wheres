import { test, expect, type Page } from '@playwright/test';

// Récap du mois par e-mail : interrupteur de Moi → Paramètres (session locale dans PASSPORT_COOKIE, comme passport-entries)
// et page de désinscription. Le jeton valide est couvert par tests/integration/recap.test.ts (il faut le secret pour le signer).
const cookie = process.env.PASSPORT_COOKIE;

test('désinscription : un lien abîmé ne change rien et le dit, sans débordement', async ({ page }) => {
  const res = await page.goto('/fr/desabonnement/?t=membre.0000');
  expect(res!.status()).toBe(400);
  expect(res!.headers()['cache-control']).toBe('private, no-store');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Ce lien ne passe pas.');
  const link = page.getByRole('link', { name: 'Ouvrir mes paramètres' });
  await expect(link).toHaveAttribute('href', '/fr/profil/parametres/#recap');
  expect((await link.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await expect(page.locator('meta[name=robots]')).toHaveAttribute('content', /noindex/);
  for (const w of [320, 390]) {
    await page.setViewportSize({ width: w, height: 800 });
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), `@${w}`).toBeLessThanOrEqual(0);
  }
});

test.describe('interrupteur des paramètres', () => {
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.describe.configure({ mode: 'serial' }); // un seul compte : pas deux réglages en même temps
  test.beforeEach(async ({ context, baseURL }) => {
    await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  });

  const recap = (page: Page) => page.getByRole('switch', { name: /Recevoir mon récap du mois par e-mail/ });
  /** Règle l'interrupteur, enregistre la section, puis relit la page : l'état vient de la base. */
  async function save(page: Page, on: boolean) {
    await page.goto('/fr/profil/parametres/');
    if ((await recap(page).isChecked()) !== on) await page.locator('#recap .track').click(); // la piste recouvre la case : on touche ce que le doigt touche
    await page.locator('#prefs').getByRole('button', { name: 'Enregistrer les préférences' }).click();
    await expect(page.locator('#prefs [role=status].msg')).toHaveText(/Préférences enregistrées/);
    await page.goto('/fr/profil/parametres/');
    await expect(recap(page)).toBeChecked({ checked: on });
  }

  test('s’active et se coupe, cible de 44 px, état écrit à côté', async ({ page }) => {
    await save(page, true);
    const label = page.locator('#recap');
    await expect(label.locator('.state .on')).toBeVisible();
    expect((await label.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await save(page, false);
    await expect(label.locator('.state .off')).toBeVisible();
    // Enregistrer une autre préférence sans toucher à l'interrupteur le laisse coupé (rien ne s'active tout seul).
    await page.locator('#prefs').getByRole('button').click();
    await page.goto('/fr/profil/parametres/');
    await expect(recap(page)).not.toBeChecked();
  });

  test.describe('sans JavaScript', () => {
    test.use({ javaScriptEnabled: false });
    test('le formulaire suffit', async ({ page }) => {
      await save(page, true);
      await save(page, false);
    });
  });

  test.describe('mouvement réduit', () => {
    test.use({ reducedMotion: 'reduce' });
    test('la pastille ne glisse pas', async ({ page }) => {
      await page.goto('/fr/profil/parametres/');
      expect(await page.locator('#recap .track').evaluate((el) => getComputedStyle(el, '::after').transitionDuration)).toBe('0s');
    });
  });
});
