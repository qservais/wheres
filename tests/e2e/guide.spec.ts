import { devices, expect, test, type Page } from '@playwright/test';

// Guide de première ouverture (app). Le téléphone est simulé : `asked` note chaque appel natif. Aucune visite, aucun gain n'est écrit.
const ua = (os: string) => `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (${os})`;
test.use({ storageState: { cookies: [], origins: [] }, userAgent: ua('ios') });
interface Fake { os?: 'ios' | 'android'; location?: boolean; notifications?: boolean; precise?: boolean; cafes?: number; offline?: boolean; launch?: string; granted?: boolean; bare?: boolean }

async function phone(page: Page, f: Fake = {}) {
  await page.addInitScript((f) => {
    const w = window as any, log = (x: string) => sessionStorage.setItem('t:asked', JSON.stringify([...JSON.parse(sessionStorage.getItem('t:asked') ?? '[]'), x]));
    const st = (w.__st = { location: !!f.granted, notifications: false, armedAt: 0, cafes: [] as unknown[], f });
    localStorage.setItem('wc:mesure', '{"ok":false,"at":9999999999999}');
    const on: Record<string, any> = (w.__on = {});
    const Nearby = {
      askLocation: async () => { log('position'); st.location = f.location !== false; return { on: st.location }; },
      arm: async () => { log('alertes'); st.notifications = st.f.notifications !== false; if (st.f.offline) throw new Error('réseau'); if (!st.notifications || st.f.precise === false) return { on: false };
        st.armedAt = Date.now(); st.cafes = Array.from({ length: st.f.cafes ?? 3 }, () => ({ name: 'Mapa', url: '' })); return { on: true }; },
      disarm: async () => {}, position: async () => ({ lat: 50.64, lon: 5.57, accuracy: 10 }),
      status: async () => ({ location: st.location, notifications: st.notifications, precise: st.f.precise !== false, lockScreen: true, armedAt: st.armedAt, failed: 0, quiet: 0, cafes: st.cafes }),
    };
    w.Capacitor = { Plugins: {
      App: { getLaunchUrl: async () => (f.launch ? { url: f.launch } : undefined), addListener: (n: string, cb: any) => { on[n] = cb; }, exitApp: () => log('quitter') },
      ...(f.os === 'android' ? {} : { Nearby, Intro: { ready: async () => {} } }), // l'iPhone joue l'intro lui-même
      ...(f.bare ? {} : { LocalNotifications: { requestPermissions: async () => { log('notifications'); return { display: f.notifications === false ? 'denied' : 'granted' }; }, schedule: async () => log('rappel'), getPending: async () => ({ notifications: [{ id: 1001 }] }), addListener() {}, cancel: async () => {} } }),
    } };
  }, f);
}
const guide = (page: Page) => page.locator('dialog[data-guide]');
const press = (page: Page, name: string) => guide(page).getByRole('button', { name, exact: true }).click();
const title = (page: Page, name: string) => expect(guide(page).getByRole('heading', { name })).toBeVisible();
const asked = (page: Page) => page.evaluate(() => JSON.parse(sessionStorage.getItem('t:asked') ?? '[]'));
const relaunch = async (page: Page) => { await page.evaluate(() => sessionStorage.removeItem('wc:app:guide:vu')); await page.goto('/fr/'); };

test('iPhone neuf, deux accords : une demande par étape, alertes vérifiées, Explorer sans compte', async ({ page }) => {
  const writes: string[] = [];
  page.on('request', (r) => { if (r.method() !== 'GET') writes.push(r.url()); });
  await phone(page);
  await page.goto('/fr/');
  await title(page, 'Tu prends un café ?');
  await expect(guide(page).getByRole('link', { name: 'Déjà membre ? Se connecter' })).toHaveAttribute('href', '/fr/connexion/?next=%2Ffr%2F');
  await press(page, 'C’est parti');
  expect(await asked(page)).toEqual([]); // rien avant le geste
  await guide(page).getByRole('button', { name: 'Utiliser ma position' }).dblclick();
  await title(page, 'Ton premier tampon');
  await expect(guide(page)).toContainText('touche « J’y suis »');
  await expect(guide(page)).toContainText('Connecte-toi pour garder tes passages.');
  await press(page, 'Voir la collection');
  await press(page, 'Continuer');
  await title(page, 'On te fait signe ?');
  await expect(guide(page)).toContainText('Étape 5 sur 6');
  await press(page, 'Activer les alertes');
  await expect(guide(page).getByRole('status')).toHaveText('Alertes activées.');
  expect(await asked(page)).toEqual(['position', 'alertes']);
  await press(page, 'Continuer');
  await title(page, 'On commence où ?');
  await expect(guide(page)).toContainText(/\d+ cafés à Liège/);
  await press(page, 'Trouver mon premier café');
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await expect(page.locator('[data-near-label]')).toHaveText('Trié par distance');
  await expect(guide(page)).toBeHidden();
  expect(writes).toEqual([]);
  await relaunch(page);
  await expect(page.locator('h1')).toBeVisible();
  await expect(guide(page)).toBeHidden(); // jamais deux fois
  expect(await asked(page)).toEqual(['position', 'alertes']);
});

test('position refusée : on continue, sans écran d’alertes ; sans localisation : rien n’est demandé', async ({ page }) => {
  await phone(page, { location: false });
  await page.goto('/fr/');
  await press(page, 'C’est parti');
  await press(page, 'Utiliser ma position');
  await expect(guide(page).getByRole('status')).toHaveText('Tu peux explorer les cafés par ville.');
  await press(page, 'Continuer');
  await expect(guide(page)).toContainText('touche « J’y suis allé »');
  await press(page, 'Retour');
  await press(page, 'Explorer sans localisation');
  await press(page, 'Voir la collection');
  await press(page, 'Continuer');
  await title(page, 'On commence où ?');
  await expect(guide(page)).toContainText('Étape 5 sur 5');
  expect(await asked(page)).toEqual(['position']);
});

for (const [name, fake, message, retry] of [
  ['notifications refusées', { notifications: false }, 'Alertes désactivées. Tu peux les autoriser dans les réglages du téléphone.', false],
  ['réseau coupé', { offline: true }, 'Impossible de vérifier les cafés pour le moment.', true],
  ['aucun café', { cafes: 0 }, 'Aucun café à proximité pour le moment.', false],
  ['position approximative', { precise: false }, 'Active « Position exacte »', true],
] as const) test(`alertes, ${name} : l’état réel, jamais un faux succès`, async ({ page }) => {
  await phone(page, { ...fake, granted: true });
  await page.goto('/fr/');
  await press(page, 'C’est parti');
  await expect(guide(page).getByRole('status')).toHaveText('Ta position est déjà activée.');
  await press(page, 'Continuer'); await press(page, 'Voir la collection'); await press(page, 'Continuer');
  await press(page, 'Activer les alertes');
  await expect(guide(page).getByRole('status')).toContainText(message);
  if (retry) { // corrigé dans les réglages, ou réseau revenu
    await page.evaluate(() => { Object.assign((window as any).__st.f, { offline: false, precise: true }); });
    await press(page, 'Réessayer');
    await expect(guide(page).getByRole('status')).toHaveText('Alertes activées.');
  }
  if (name === 'notifications refusées') { // accordées dans les réglages : le bouton revient au retour dans l'app
    await page.evaluate(() => { (window as any).__st.f.notifications = true; document.dispatchEvent(new Event('visibilitychange')); });
    await press(page, 'Activer les alertes');
    await expect(guide(page).getByRole('status')).toHaveText('Alertes activées.');
  }
  await press(page, 'Continuer');
  await title(page, 'On commence où ?');
  expect(await asked(page)).not.toContain('position');
});

test('Plus tard : rien de programmé. Passer : Explorer, puis plus jamais. Interrompu : on reprend où l’on était', async ({ page }) => {
  await phone(page, { granted: true });
  await page.goto('/fr/');
  await press(page, 'C’est parti'); await press(page, 'Continuer'); await press(page, 'Voir la collection');
  await relaunch(page);
  await title(page, 'À toi le quartier !');
  await press(page, 'Continuer');
  await press(page, 'Plus tard');
  await title(page, 'On commence où ?');
  await press(page, 'Retour');
  await press(page, 'Passer');
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await relaunch(page);
  await expect(page.locator('h1')).toBeVisible();
  await expect(guide(page)).toBeHidden();
  expect(await asked(page)).toEqual([]);
  expect(await page.evaluate(() => localStorage.getItem('wc:app:nearby'))).toBeNull();
});

test('lien entrant : le guide ne s’interpose pas, et attend l’ouverture suivante', async ({ page }) => {
  await phone(page, { launch: 'https://wheres.coffee/fr/belgique/liege/mapa/' });
  await page.goto('/fr/');
  await page.waitForTimeout(600);
  await expect(guide(page)).toBeHidden();
  expect(await page.evaluate(() => [localStorage.getItem('wc:app:guide'), document.documentElement.dataset.guide ?? null])).toEqual([null, null]);
});

test('lien touché pendant le guide : il s’efface, sans se dire terminé', async ({ page }) => {
  await phone(page);
  await page.goto('/fr/');
  await title(page, 'Tu prends un café ?');
  await page.evaluate(() => (window as any).__on.appUrlOpen({ url: 'https://wheres.coffee/fr/carte/' }));
  await expect(page).toHaveURL(/\/fr\/carte\/$/);
  await expect(guide(page)).toBeHidden();
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('wc:app:guide')!).end ?? null)).toBeNull();
});

test('app déjà utilisée : le guide n’est que dans Moi ; le rejouer ne touche à aucun choix', async ({ page }) => {
  await phone(page, { granted: true });
  await page.addInitScript(() => localStorage.setItem('wc:app:nearby-asked', '1'));
  await page.goto('/fr/');
  await page.waitForTimeout(600);
  await expect(guide(page)).toBeHidden();
  await page.goto('/fr/profil/');
  const before = await page.evaluate(() => JSON.stringify(localStorage));
  await page.getByRole('button', { name: 'Revoir le guide de départ' }).click();
  await title(page, 'Tu prends un café ?');
  await press(page, 'C’est parti'); await press(page, 'Continuer');
  await press(page, 'Fermer');
  await expect(guide(page)).toBeHidden();
  await expect(page).toHaveURL(/\/fr\/profil\/$/);
  expect(await page.evaluate(() => JSON.stringify(localStorage))).toBe(before);
  expect(await asked(page)).toEqual([]);
});

test.describe('Android', () => {
  test.use({ userAgent: ua('android') });
  test('sans proximité : le rappel du week-end, le retour du téléphone, aucune promesse en trop', async ({ page }) => {
    await phone(page, { os: 'android' });
    await page.goto('/fr/');
    await expect(guide(page)).toBeVisible({ timeout: 10_000 }); // l'intro du site passe d'abord
    await press(page, 'C’est parti');
    await expect(guide(page).getByRole('button', { name: 'Utiliser ma position' })).toHaveCount(0);
    await press(page, 'Continuer');
    await page.evaluate(() => (window as any).__on.backButton({ canGoBack: true }));
    await title(page, 'Un café dans le coin ?');
    await press(page, 'Continuer'); await press(page, 'Voir la collection'); await press(page, 'Continuer');
    await title(page, 'Une idée pour le week-end ?');
    await press(page, 'Activer le rappel');
    await expect(guide(page).getByRole('status')).toHaveText('Rappel activé.');
    expect(await asked(page)).toEqual(['notifications', 'rappel']);
    await press(page, 'Continuer');
    await title(page, 'On commence où ?');
  });
});

test('navigateur : ni guide, ni demande', async ({ browser, baseURL }) => {
  const page = await (await browser.newContext({ baseURL, userAgent: devices['iPhone 13'].userAgent })).newPage();
  await phone(page);
  await page.goto('/fr/');
  await page.waitForTimeout(800);
  await expect(guide(page)).toBeHidden();
  expect(await asked(page)).toEqual([]);
  await page.context().close();
});

test('320 et 390 px, grand texte, mouvement réduit : tout s’atteint, rien ne déborde', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await phone(page, { granted: true });
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/fr/');
  await title(page, 'Tu prends un café ?');
  for (let i = 0; i < 6; i++) {
    for (const [width, height, size] of [[320, 568, '135%'], [320, 568, '100%'], [390, 844, '135%']] as const) {
      await page.setViewportSize({ width, height });
      await page.evaluate((s) => { document.documentElement.style.fontSize = s; }, size);
      const o = await guide(page).evaluate((d) => { const b = d.querySelector('[data-guide-body]')!, go = d.querySelector('[data-guide-go]')!.getBoundingClientRect(); return { x: Math.max(d.scrollWidth - d.clientWidth, b.scrollWidth - b.clientWidth), y: d.scrollHeight - d.clientHeight, low: go.bottom - innerHeight, room: b.clientHeight, focus: document.activeElement?.tagName }; });
      expect(o.x, `étape ${i} @${width} ${size}`).toBeLessThanOrEqual(0);
      expect(o.y).toBeLessThanOrEqual(0);
      expect(o.low).toBeLessThanOrEqual(0);
      expect(o.room, `texte lisible, étape ${i} @${width} ${size}`).toBeGreaterThan(150);
      expect(o.focus).toBe('H2');
    }
    if (i < 5) await page.locator(i === 4 ? '[data-guide-other]' : '[data-guide-go]').click();
  }
});
