import { expect, test, type Page } from '@playwright/test';

// « Mes petites manies » (issue 193) : le mois du membre dans Moi, sa page privée, le partage relu avant d'être envoyé.
// Données fictives (scripts/e2e-prepare.ts) : le compte « Comme d’hab ? » a trois visites notées en décembre 2026, dans un seul café. Le calcul est prouvé par tests/unit/manies.test.ts.
const DHAB = process.env.DHAB_COOKIE, VIDE = process.env.YEAR_EMPTY_COOKIE;
test.skip(!DHAB || !VIDE, 'DHAB_COOKIE ou YEAR_EMPTY_COOKIE absent : pas de session locale');

const MOIS = '/fr/passport/mois/';
/** Connecte la page et fige le jour du serveur de dev. WebKit n'envoie pas un cookie « Secure » en http : la session y est ajoutée à chaque requête. */
async function membre(page: Page, baseURL: string, session = DHAB!, now = '2026-12-22T10:00:00Z') {
  const { hostname: domain, origin } = new URL(baseURL);
  await page.context().addCookies([{ name: 'wc_maintenant', value: now, domain, path: '/' }]);
  if (page.context().browser()!.browserType().name() !== 'webkit') await page.context().addCookies([{ name: '__Secure-better-auth.session_token', value: session, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  else await page.route((u) => u.origin === origin && /^\/(fr|api)\//.test(u.pathname), async (r) => {
    const jar = (await page.context().cookies(origin)).map((c) => `${c.name}=${c.value}`);
    await r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: [...jar, `__Secure-better-auth.session_token=${session}`].join('; ') } }) });
  });
}
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));

test('dans Moi, une ligne mène au mois : chiffres, part avec son dénominateur, page privée', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto('/fr/profil/');
  const row = page.locator('[data-manies-row]');
  await expect(row).toContainText('Décembre 2026 : 3 passages dans 1 café');
  await row.click();
  await expect(page).toHaveURL(/\/fr\/passport\/mois\/$/);
  const res = await page.reload();
  expect(res!.headers()['cache-control']).toBe('private, no-store');
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
  const sheet = page.locator('.mois');
  await expect(sheet.getByRole('heading', { name: 'décembre 2026' })).toBeVisible();
  await expect(sheet.locator('.figs')).toHaveText(/passages\s*3.*café différent\s*1.*nouveau café\s*1/s);
  // Trois visites notées, sans boisson ni heure : seul le quartier est fiable, et il dit sur combien de passages.
  await expect(sheet.locator('[data-manie]')).toHaveCount(1);
  await expect(sheet.locator('[data-manie="quartier"] small')).toHaveText('3 de tes 3 passages, soit 100 %');
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);
  await page.screenshot({ path: 'test-results/manies-390.png', fullPage: true });
});

test('partage : le texte relu et modifié par le membre, sans café, quartier ni nom', async ({ page, baseURL }) => {
  await page.addInitScript(() => Object.defineProperty(navigator, 'share', { configurable: true, value: (d: ShareData) => { (window as never as { shared: ShareData }).shared = d; return Promise.resolve(); } }));
  await membre(page, baseURL!);
  await page.goto(MOIS);
  const text = page.getByLabel('Ton message, à relire et à modifier');
  await expect(text).toHaveValue('Mon mois de décembre 2026 en cafés : 3 passages dans 1 café, dont 1 nouveau.');
  const quartier = (await page.locator('[data-manie="quartier"] dd').evaluate((el) => el.firstChild!.textContent))!;
  expect(await text.inputValue()).not.toContain(quartier);
  expect(await page.evaluate(() => (window as never as { shared?: ShareData }).shared)).toBeUndefined(); // rien ne part à l'ouverture
  await text.fill('Trois cafés ce mois-ci.');
  await page.getByRole('button', { name: 'Partager' }).click();
  expect(await page.evaluate(() => (window as never as { shared: ShareData }).shared)).toEqual({ title: 'Mon mois en cafés', text: 'Trois cafés ce mois-ci.', url: `${new URL(baseURL!).origin}/fr/` });
});

test('sans Web Share : le même texte se copie, avec l’adresse du site', async ({ page, baseURL, browserName }) => {
  test.skip(browserName === 'webkit', 'Safari a Web Share');
  await page.addInitScript(() => Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: (t: string) => { (window as never as { copied: string }).copied = t; return Promise.resolve(); } } }));
  await membre(page, baseURL!);
  await page.goto(MOIS);
  await page.getByRole('button', { name: 'Copier le texte' }).click();
  await expect(page.getByRole('status').filter({ hasText: 'Texte copié.' })).toBeVisible();
  expect(await page.evaluate(() => (window as never as { copied: string }).copied)).toBe(`Mon mois de décembre 2026 en cafés : 3 passages dans 1 café, dont 1 nouveau. ${new URL(baseURL!).origin}/fr/`);
});

test('mois vide, mois précédent, changement d’année et mois refusés', async ({ page, baseURL }) => {
  // Le 2 janvier 2027 : janvier est vide, décembre 2026 reste lisible, et Moi montre le dernier mois qui raconte quelque chose.
  await membre(page, baseURL!, DHAB!, '2027-01-02T10:00:00Z');
  await page.goto(MOIS);
  await expect(page.locator('.mois').getByRole('heading', { name: 'janvier 2027' })).toBeVisible();
  await expect(page.locator('[data-empty]')).toBeVisible();
  await expect(page.locator('[data-manies-share]')).toHaveCount(0);
  await page.getByRole('link', { name: /Mois précédent/ }).click();
  await expect(page).toHaveURL(/mois\/\?m=2026-12$/);
  await expect(page.locator('.mois').getByRole('heading', { name: 'décembre 2026' })).toBeVisible();
  await expect(page.locator('.mois header p')).toHaveCount(0); // mois fini : plus de « Jusqu’à aujourd’hui »
  await page.goto('/fr/profil/');
  await expect(page.locator('[data-manies-row]')).toHaveAttribute('href', '/fr/passport/mois/?m=2026-12');
  // Un mois futur ou mal écrit retombe sur le mois en cours.
  for (const m of ['2027-02', '2026-13', 'x']) {
    await page.goto(`${MOIS}?m=${m}`);
    await expect(page.locator('.mois').getByRole('heading', { name: 'janvier 2027' })).toBeVisible();
  }
});

test('membre sans passage : pas de ligne dans Moi, une page qui le dit', async ({ page, baseURL }) => {
  await membre(page, baseURL!, VIDE!);
  await page.goto('/fr/profil/');
  await expect(page.locator('[data-manies-row]')).toHaveCount(0);
  await page.goto(MOIS);
  await expect(page.locator('[data-empty]')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Explorer les cafés' })).toBeVisible();
  await expect(page.getByRole('link', { name: /Mois précédent/ })).toHaveCount(0);
});

test('réglage : désactiver retire la ligne et vide la page, réactiver les rend', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto('/fr/profil/parametres/#manies');
  const sw = page.getByRole('switch', { name: /Mes petites manies/ });
  await expect(sw).toBeChecked();
  await sw.uncheck({ force: true });
  await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
  await expect(page.getByRole('switch', { name: /Mes petites manies/ })).not.toBeChecked();
  await expect(page.getByRole('switch', { name: /Suggestions/ })).toBeChecked(); // réglage indépendant
  await page.goto('/fr/profil/');
  await expect(page.locator('[data-manies-row]')).toHaveCount(0);
  await page.goto(MOIS);
  await expect(page.getByText('Désactivées sur cet appareil.')).toBeVisible();
  await expect(page.locator('.mois')).toHaveCount(0);
  await page.getByRole('link', { name: 'Ouvrir les paramètres' }).click();
  await page.locator('#manies .track').click(); // le geste du membre, une fois l'écran posé : un clic forcé pouvait tomber pendant l'arrivée de la page
  await expect(page.getByRole('switch', { name: /Mes petites manies/ })).toBeChecked();
  await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
  await expect(page.getByText('Préférences enregistrées.')).toBeVisible(); // l'enregistrement est fini avant de quitter la page
  await page.goto('/fr/profil/');
  await expect(page.locator('[data-manies-row]')).toHaveCount(1);
});

test('invité : la page demande de se connecter', async ({ page }) => {
  await page.goto(MOIS);
  await expect(page).toHaveURL(/\/fr\/connexion\/\?next=/);
});
