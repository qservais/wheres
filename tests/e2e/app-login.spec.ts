import { existsSync, readFileSync } from 'node:fs';
import { devices, expect, test } from '@playwright/test';

// Connexion dans l'app (webview Capacitor) : code à 6 chiffres reçu par e-mail ; sur iPhone, Apple et Google par les fenêtres du système.
test.describe('dans l’app', () => {
  test.use({
    userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)`,
    // Le limiteur compte par IP (15 codes/min) : une IP par lancement, sinon relancer le test dans la minute échoue. En prod, Cloudflare écrase cet en-tête.
    extraHTTPHeaders: { 'cf-connecting-ip': `10.9.${Math.floor(Math.random() * 256)}.${Math.floor(Math.random() * 256)}` },
  });

  test('adresse → écran du code, sans bouton Google', async ({ page }) => {
    const email = `e2e-app-${Date.now()}@example.com`; // le plafond d'envois compte par adresse
    await page.goto('/fr/connexion/?next=%2Ffr%2Ffavorites%2F');
    await expect(page.getByRole('button', { name: 'Continuer avec Google' })).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Recevoir un lien de connexion' })).toHaveCount(0);

    await page.getByLabel('Adresse e-mail').fill(email);
    await page.getByRole('button', { name: 'Recevoir un code' }).click();

    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tape ton code');
    await expect(page.getByText(email)).toBeVisible();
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

test.describe('dans l’app iPhone, fenêtres natives', () => {
  test.use({
    userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)`,
    extraHTTPHeaders: { 'cf-connecting-ip': `10.8.${Math.floor(Math.random() * 256)}.${Math.floor(Math.random() * 256)}` },
  });
  /** `apple` : ce que rend la fenêtre du système. */
  const withSignIn = (page: import('@playwright/test').Page, apple: object) => page.addInitScript((r: any) => {
    (window as any).Capacitor = { Plugins: { SignIn: { apple: () => (r.reject ? Promise.reject(r.reject) : Promise.resolve(r)) } } };
  }, apple);

  test('boutons visibles ; fenêtre refermée = silence, panne = message', async ({ page }) => {
    await withSignIn(page, { reject: { code: 'CANCELED' } });
    await page.goto('/fr/connexion/');
    const apple = page.getByRole('button', { name: 'Continuer avec Apple' });
    expect((await apple.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await apple.click();
    await expect(page.locator('[data-native-error]')).toBeHidden();
    await page.evaluate(() => { (window as any).Capacitor.Plugins.SignIn.apple = () => Promise.reject({ code: 'FAILED' }); });
    await apple.click();
    await expect(page.locator('[data-native-error]')).toBeVisible();
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  });

  test('jeton invalide : refusé par le serveur, on reste sur la page avec une explication', async ({ page }) => {
    await withSignIn(page, { token: 'faux', nonce: 'n' });
    await page.goto('/fr/connexion/?next=%2Ffr%2Ffavorites%2F');
    await page.getByRole('button', { name: 'Continuer avec Apple' }).click();
    await expect(page.getByText('La connexion avec Apple n\'a pas abouti')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Recevoir un code' })).toBeVisible();
  });
});

test('hors de l’app : lien de connexion, pas de code', async ({ page }) => {
  await page.goto('/fr/connexion/');
  await expect(page.getByRole('button', { name: 'Recevoir un lien de connexion' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Recevoir un code' })).toHaveCount(0);
});

// Sur le web, le code à 6 chiffres est le repli quand le lien ne marche pas (antivirus de messagerie qui l'ouvre avant le membre).
test.describe('sur le web, repli par code', () => {
  // Une IP et une adresse par lancement : le limiteur compte par IP, le plafond d'envois par adresse.
  test.use({ extraHTTPHeaders: { 'cf-connecting-ip': `10.7.${Math.floor(Math.random() * 256)}.${Math.floor(Math.random() * 256)}` } });
  const email = `e2e-repli-${Date.now()}@example.test`;
  // En dev, les mails sortent dans le journal du serveur au lieu de partir.
  const LOG = '.astro/dev.log';

  test('« Va voir ta boîte mail » propose un code ; le bon code connecte et ramène à la page demandée', async ({ page }) => {
    await page.goto('/fr/connexion/?next=%2Ffr%2Ffavorites%2F');
    await page.getByLabel('Adresse e-mail').fill(email);
    await page.getByRole('button', { name: 'Recevoir un lien de connexion' }).click();
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Va voir ta boîte mail');
    const instead = page.getByRole('button', { name: 'Recevoir un code à la place' });
    expect((await instead.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await instead.click();

    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tape ton code');
    await expect(page.getByText(email)).toBeVisible();
    const code = page.getByLabel('Code à 6 chiffres');
    await code.fill('000000');
    await page.getByRole('button', { name: 'Valider' }).click();
    await expect(page.locator('p[role="alert"]')).toBeVisible();
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tape ton code');

    test.skip(!existsSync(LOG), 'pas de journal du serveur de dev ici : le code reçu ne peut pas être lu');
    const sent = [...readFileSync(LOG, 'utf8').matchAll(new RegExp(`à ${email.replace(/[.+]/g, '\\$&')} — Ton code Where's Coffee\\? : (\\d{6})`, 'g'))].at(-1)?.[1];
    expect(sent).toMatch(/^\d{6}$/);
    await page.getByLabel('Code à 6 chiffres').fill(sent!);
    await page.getByRole('button', { name: 'Valider' }).click();
    await expect(page).toHaveURL(/\/fr\/favorites\/$/);
  });

  test('sixième demande de l’heure : le refus dit combien de temps attendre, l’adresse reste saisie', async ({ page }) => {
    const field = page.getByLabel('Adresse e-mail'), send = page.getByRole('button', { name: 'Recevoir un lien de connexion' });
    for (let i = 0; i < 6; i++) {
      await page.goto('/fr/connexion/');
      await field.fill(`plafond-${email}`);
      await send.click();
      if (i < 5) await expect(page.getByRole('heading', { level: 1 })).toHaveText('Va voir ta boîte mail');
    }
    await expect(page.locator('p[role="alert"]')).toHaveText(/^Trop de demandes pour cette adresse\. Réessaie dans \d+\u00A0minutes\.$/);
    await expect(field).toHaveValue(`plafond-${email}`);
  });

  test('lien refroidi ou déjà servi : le code est proposé à côté d’un nouveau lien', async ({ page }) => {
    await page.goto('/fr/connexion/?erreur=lien');
    await expect(page.locator('p[role="alert"]')).toContainText('reçois un code à taper à la place');
    await expect(page.getByRole('button', { name: 'Recevoir un lien de connexion' })).toBeVisible();
    await page.getByLabel('Adresse e-mail').fill(`autre-${email}`);
    await page.getByRole('button', { name: 'Recevoir un code à la place' }).click();
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tape ton code');
    await expect(page.getByLabel('Code à 6 chiffres')).toBeFocused();
  });
});
