import { test, expect } from '@playwright/test';
import { SCANNER } from '../../src/lib/features';
import { haversineMeters } from '../../src/lib/geo';

// Scanner de tampon du passeport : caméra refusée (getUserMedia simulé) → import photo proposé, fermeture propre.
// Session locale dans PASSPORT_COOKIE, comme passport-entries.spec.ts.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale pour le passeport');
test.skip(!SCANNER, 'scanner mis de côté (lib/features)'); // l'autre état : scanner-masque.spec.ts

test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await context.addInitScript(() => {
    (window as any).__gum = 0;
    // Compte les lectures de position : aucune au chargement, une seule après « Je suis sur place ».
    (window as any).__geo = 0;
    const read = navigator.geolocation.getCurrentPosition.bind(navigator.geolocation);
    navigator.geolocation.getCurrentPosition = (...a: Parameters<Geolocation['getCurrentPosition']>) => { (window as any).__geo++; read(...a); };
    Object.defineProperty(navigator, 'mediaDevices', {
      configurable: true,
      value: { getUserMedia: async () => { (window as any).__gum++; throw new DOMException('refusé', 'NotAllowedError'); } },
    });
  });
});

test('caméra refusée : import photo, réessayer, fermer', async ({ page }) => {
  await page.goto('/fr/passport/');
  const dlg = page.locator('dialog[data-scanner]');
  await expect(dlg).toBeHidden();
  await page.locator('header [data-scan-open]').click();
  await expect(dlg).toBeVisible();
  await expect(dlg.getByRole('status')).toContainText('Caméra refusée');
  await expect(dlg.getByText('Importer une photo')).toBeVisible();
  await expect(dlg.locator('input[type=file][accept="image/*"]')).toHaveCount(1);
  await expect(dlg.getByText('appareil photo de ton téléphone')).toBeVisible();
  await dlg.getByRole('button', { name: 'Réessayer' }).click();
  await expect.poll(() => page.evaluate(() => (window as any).__gum)).toBe(2);
  await dlg.getByRole('button', { name: 'Fermer le scanner' }).click();
  await expect(dlg).toBeHidden();
  expect(page.url()).toMatch(/\/fr\/passport\/$/);
});

test('depuis le journal aussi, par l’en-tête', async ({ page }) => {
  await page.goto('/fr/passport/journal/');
  await page.locator('header [data-scan-open]').click();
  await expect(page.locator('dialog[data-scanner]')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog[data-scanner]')).toBeHidden();
});

// « Je suis sur place » : position simulée par le contexte Playwright, vraie route POST /api/nearby.
const onSite = async (page: import('@playwright/test').Page) => {
  const sent: string[] = [];
  page.on('request', (r) => { if (r.url().includes('/api/nearby')) sent.push(`${r.method()} ${new URL(r.url()).pathname}${new URL(r.url()).search} ${r.postData()}`); });
  await page.goto('/fr/passport/');
  await page.locator('header [data-scan-open]').click();
  const dlg = page.locator('dialog[data-scanner]');
  await expect(dlg.getByRole('status')).toContainText('Caméra refusée');
  expect(await page.evaluate(() => (window as any).__geo)).toBe(0); // jamais de position sans le geste
  await dlg.getByRole('button', { name: 'Je suis sur place' }).click();
  return { dlg, sent };
};

test('sur place, un café à portée : « Tu es chez … ? », un toucher mène à la fiche prête à tamponner', async ({ page, context, request }) => {
  // Un café sans voisin (les autres à plus de 400 m) : la proposition est sans ambiguïté, quelles que soient les données locales.
  const { cafes } = (await (await request.get('/api/cafes.json?city=liege')).json()) as { cafes: { name: string; slug: string; lat: number; lon: number }[] };
  const cafe = cafes.find((c) => cafes.every((o) => o === c || haversineMeters(c, o) > 400))!;
  await context.grantPermissions(['geolocation']);
  await context.setGeolocation({ latitude: cafe.lat, longitude: cafe.lon, accuracy: 10 });
  const { dlg, sent } = await onSite(page);
  await expect(dlg.getByRole('status')).toHaveText(new RegExp(`^Tu es chez ${cafe.name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\s\\?$`));
  const yes = dlg.getByRole('link', { name: 'Oui, tamponner' });
  await expect(yes).toBeFocused();
  await expect(dlg.locator('.qs-view')).toBeHidden();
  await expect(dlg.getByRole('button', { name: 'Scanner le QR' })).toBeVisible(); // le QR reste à un toucher
  expect(await page.evaluate(() => (window as any).__geo)).toBe(1);
  // La position part une fois, dans le corps d'un POST, jamais dans l'URL.
  expect(sent).toEqual([`POST /api/nearby/ ${JSON.stringify({ lat: cafe.lat, lon: cafe.lon, accuracy: 10 })}`]);
  await yes.click();
  await expect(page).toHaveURL(new RegExp(`/fr/belgique/liege/${cafe.slug}/\\?scan=1$`));
  await expect(page.getByRole('heading', { name: 'Tamponner mon passeport' })).toBeVisible(); // parcours ?scan=1 existant, rien n'est encore consigné
});

test('sur place, aucun café à portée : le plus proche, sa distance, un lien vers sa fiche', async ({ page, context }) => {
  await context.grantPermissions(['geolocation']);
  await context.setGeolocation({ latitude: 0, longitude: 0, accuracy: 10 });
  const { dlg } = await onSite(page);
  await expect(dlg.getByRole('status')).toHaveText(/^Aucun café à portée\. Le plus proche\s: .+, à [\d,]+\skm\.$/);
  const go = dlg.locator('[data-qs-found] a');
  await expect(go).toHaveText(/^Voir .+ et y aller$/);
  await expect(go).toHaveAttribute('href', /^\/fr\/[a-z0-9-]+\/[a-z0-9-]+\/[a-z0-9-]+\/$/); // la fiche, sans ?scan=1 : pas de tampon à distance
  await expect(dlg.getByRole('button', { name: 'Je suis sur place' })).toBeVisible();
});

test('sur place, position refusée : message clair, rien n’est envoyé, le scanner QR reste utilisable', async ({ page }) => {
  const { dlg, sent } = await onSite(page);
  await expect(dlg.getByRole('status')).toContainText('Position refusée');
  await expect(dlg.locator('[data-qs-found] a')).toHaveCount(0);
  expect(sent).toEqual([]);
  await expect(dlg.getByText('Importer une photo')).toBeVisible();
  await dlg.getByRole('button', { name: 'Scanner le QR' }).click();
  await expect.poll(() => page.evaluate(() => (window as any).__gum)).toBe(2);
  await expect(dlg.locator('.qs-view')).toBeVisible();
});

test('sur place, session expirée entre-temps : « Reconnecte-toi » et un lien qui ramène ici, plus « Connexion perdue »', async ({ page, context }) => {
  await context.grantPermissions(['geolocation']);
  await context.setGeolocation({ latitude: 0, longitude: 0, accuracy: 10 });
  await page.goto('/fr/passport/');
  await page.locator('header [data-scan-open]').click();
  const dlg = page.locator('dialog[data-scanner]');
  await expect(dlg.getByRole('status')).toContainText('Caméra refusée');
  await context.clearCookies(); // la session expire pendant que la page est ouverte
  await dlg.getByRole('button', { name: 'Je suis sur place' }).click();
  await expect(dlg.getByRole('status')).toHaveText('Ta session s’est refermée. Reconnecte-toi pour tamponner.');
  await expect(dlg.getByRole('button', { name: 'Scanner le QR' })).toBeVisible();
  const login = dlg.getByRole('link', { name: 'Me reconnecter' });
  await expect(login).toHaveAttribute('href', '/fr/connexion/?next=%2Ffr%2Fpassport%2F');
  await login.click();
  await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fpassport%2F$/);
  await expect(page.getByLabel('Adresse e-mail')).toBeVisible();
});
