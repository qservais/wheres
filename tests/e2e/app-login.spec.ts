import { devices, expect, test } from '@playwright/test';

// Connexion dans l'app (webview Capacitor) : ni Google ni lien magique, un code à 6 chiffres reçu par e-mail.
test.describe('dans l’app', () => {
  test.use({
    userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)`,
    // Le limiteur compte par IP (3 codes/min) : une IP par lancement, sinon relancer le test dans la minute échoue. En prod, Cloudflare écrase cet en-tête.
    extraHTTPHeaders: { 'cf-connecting-ip': `10.9.${Math.floor(Math.random() * 256)}.${Math.floor(Math.random() * 256)}` },
  });

  test('adresse → écran du code, sans bouton Google', async ({ page }) => {
    await page.goto('/fr/connexion/?next=%2Ffr%2Ffavorites%2F');
    await expect(page.getByRole('button', { name: 'Continuer avec Google' })).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Recevoir un lien de connexion' })).toHaveCount(0);

    await page.getByLabel('Adresse e-mail').fill('e2e-app@example.com');
    await page.getByRole('button', { name: 'Recevoir un code' }).click();

    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tape ton code');
    await expect(page.getByText('e2e-app@example.com')).toBeVisible();
    const code = page.getByLabel('Code à 6 chiffres');
    await expect(code).toHaveAttribute('inputmode', 'numeric');
    await expect(code).toHaveAttribute('autocomplete', 'one-time-code');
    expect((await code.boundingBox())!.height).toBeGreaterThanOrEqual(56);
    await expect(page.getByRole('button', { name: 'Valider' })).toBeVisible();
    const resend = page.getByRole('button', { name: 'Renvoyer un code' });
    expect((await resend.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(page.getByRole('link', { name: "Changer d'adresse" })).toHaveAttribute('href', '/fr/connexion/?next=%2Ffr%2Ffavorites%2F');
    await expect(page.getByRole('button', { name: 'Continuer avec Google' })).toHaveCount(0);

    // Un code faux garde l'écran du code et le dit en clair.
    await code.fill('000000');
    await page.getByRole('button', { name: 'Valider' }).click();
    await expect(page.locator('p[role="alert"]')).toBeVisible();
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tape ton code');
    await expect(page.getByLabel('Code à 6 chiffres')).toBeVisible();
  });
});

test('hors de l’app : lien de connexion, pas de code', async ({ page }) => {
  await page.goto('/fr/connexion/');
  await expect(page.getByRole('button', { name: 'Recevoir un lien de connexion' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Recevoir un code' })).toHaveCount(0);
});
