import { devices, expect, test, type Page } from '@playwright/test';

// Guide de première ouverture (app). Le téléphone est simulé : `asked` note chaque appel natif. Aucune visite, aucun gain n'est écrit.
const ua = (os: string) => `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (${os})`;
test.use({ storageState: { cookies: [], origins: [] }, userAgent: ua('ios') });
interface Fake { os?: 'ios' | 'android'; location?: boolean; notifications?: boolean; precise?: boolean; cafes?: number; offline?: boolean; launch?: string; granted?: boolean; notified?: boolean; mute?: boolean; bare?: boolean }

async function phone(page: Page, f: Fake = {}) {
  await page.addInitScript((f) => {
    const w = window as any, log = (x: string) => sessionStorage.setItem('t:asked', JSON.stringify([...JSON.parse(sessionStorage.getItem('t:asked') ?? '[]'), x]));
    const st = (w.__st = { location: !!f.granted, notifications: !!f.notified, armedAt: 0, cafes: [] as unknown[], f });
    localStorage.setItem('wc:mesure', '{"ok":false,"at":9999999999999}');
    const on: Record<string, any> = (w.__on = {});
    const Nearby = {
      askLocation: async () => { log('position'); if (f.mute) return new Promise(() => {}); st.location = f.location !== false; return { on: st.location }; },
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
/** Un quart de seconde après un changement d'écran, l'appui compte comme un double appui et il est ignoré. */
const press = async (page: Page, name: string) => { const b = guide(page).getByRole('button', { name, exact: true }); await expect(b).toBeVisible(); await page.waitForTimeout(260); await b.click(); };
const title = (page: Page, name: string) => expect(guide(page).getByRole('heading', { name })).toBeVisible();
const asked = (page: Page) => page.evaluate(() => JSON.parse(sessionStorage.getItem('t:asked') ?? '[]'));
/** Écran qui prépare une demande du téléphone : un seul bouton « Continuer », aucune sortie. */
const onlyContinue = async (page: Page) => {
  await expect(guide(page).locator('footer .act:visible')).toHaveText(['Continuer']);
  await expect(guide(page).getByRole('button', { name: /Passer|Plus tard|sans localisation/ })).toHaveCount(0);
};
const relaunch = async (page: Page) => { await page.evaluate(() => sessionStorage.removeItem('wc:app:guide:vu')); await page.goto('/fr/'); };

test('iPhone neuf, deux accords : une demande par étape, alertes vérifiées, Explorer sans compte', async ({ page }) => {
  const writes: string[] = [];
  page.on('request', (r) => { if (r.method() !== 'GET') writes.push(r.url()); });
  await phone(page);
  await page.goto('/fr/');
  await title(page, 'Tu prends un café ?');
  await expect(guide(page).getByRole('link', { name: 'Déjà membre ? Me connecter' })).toHaveAttribute('href', '/fr/connexion/?next=%2Ffr%2F');
  await press(page, 'C’est parti');
  expect(await asked(page)).toEqual([]); // rien avant le geste
  await onlyContinue(page);
  await page.waitForTimeout(260);
  await guide(page).getByRole('button', { name: 'Continuer' }).dblclick(); // double appui : une seule demande, une seule étape
  await title(page, 'Ton premier tampon');
  await expect(guide(page)).toContainText('touche « J’y suis »');
  await expect(guide(page)).toContainText('Connecte-toi pour garder tes passages.');
  await press(page, 'Voir la collection');
  await press(page, 'Continuer');
  await title(page, 'On te fait signe ?');
  await expect(guide(page)).toContainText('Étape 5 sur 6');
  await onlyContinue(page);
  await press(page, 'Continuer');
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

test('position refusée : la suite s’enchaîne, sans message ni écran d’alertes, et rien n’est redemandé', async ({ page }) => {
  await phone(page, { location: false });
  await page.goto('/fr/');
  await press(page, 'C’est parti');
  await onlyContinue(page);
  await press(page, 'Continuer');
  await title(page, 'Ton premier tampon');
  await expect(guide(page)).toContainText('touche « Tamponner »');
  await press(page, 'Retour'); // la réponse est donnée : ce n'est plus un écran de demande
  await expect(guide(page).getByRole('status')).toHaveText('Tu peux explorer les cafés par ville.');
  await expect(guide(page).getByRole('button', { name: 'Passer' })).toBeVisible();
  await press(page, 'Continuer');
  await press(page, 'Voir la collection');
  await press(page, 'Continuer');
  await title(page, 'On commence où ?');
  await expect(guide(page)).toContainText('Étape 5 sur 5');
  await press(page, 'Trouver mon premier café');
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  expect(await asked(page)).toEqual(['position']);
});

test('notifications refusées : on arrive au bout sans insister, rien n’est programmé', async ({ page }) => {
  await phone(page, { notifications: false });
  await page.goto('/fr/');
  await press(page, 'C’est parti'); await press(page, 'Continuer'); await press(page, 'Voir la collection'); await press(page, 'Continuer');
  await title(page, 'On te fait signe ?');
  await press(page, 'Continuer');
  await title(page, 'On commence où ?');
  expect(await asked(page)).toEqual(['position', 'alertes']);
  expect(await page.evaluate(() => localStorage.getItem('wc:app:nearby'))).toBeNull();
});

test('le téléphone ne répond jamais : on n’est pas bloqué', async ({ page }) => {
  await page.clock.install();
  await phone(page, { mute: true });
  await page.goto('/fr/');
  await page.clock.runFor(2000);
  await press(page, 'C’est parti');
  await press(page, 'Continuer');
  await title(page, 'Un café dans le coin ?');
  await page.clock.runFor(31_000);
  await title(page, 'Ton premier tampon');
});

for (const [name, fake, message, retry] of [
  ['réseau coupé', { offline: true }, 'Impossible de vérifier les cafés pour le moment.', true],
  ['aucun café', { cafes: 0 }, 'Aucun café ouvert à proximité pour le moment.', false],
  ['position approximative', { precise: false }, 'Active « Position exacte »', true],
] as const) test(`alertes, ${name} : l’état réel, jamais un faux succès`, async ({ page }) => {
  await phone(page, { ...fake, granted: true });
  await page.goto('/fr/');
  await press(page, 'C’est parti');
  await expect(guide(page).locator('[data-guide-note]')).toHaveText(''); // position déjà permise : on ne le redit pas (issue 198)
  await press(page, 'Continuer'); await press(page, 'Voir la collection'); await press(page, 'Continuer');
  await onlyContinue(page);
  await press(page, 'Continuer');
  await expect(guide(page).getByRole('status')).toContainText(message);
  if (retry) { // corrigé dans les réglages, ou réseau revenu
    await page.evaluate(() => { Object.assign((window as any).__st.f, { offline: false, precise: true }); });
    await press(page, 'Réessayer');
    await expect(guide(page).getByRole('status')).toHaveText('Alertes activées.');
  }
  await press(page, 'Continuer');
  await title(page, 'On commence où ?');
  expect(await asked(page)).not.toContain('position');
});

test('notifications déjà permises : aucune demande ne suit, donc un vrai choix ; « Plus tard » ne programme rien', async ({ page }) => {
  await phone(page, { granted: true, notified: true });
  await page.goto('/fr/');
  await press(page, 'C’est parti'); await press(page, 'Continuer'); await press(page, 'Voir la collection'); await press(page, 'Continuer');
  await expect(guide(page).getByRole('button', { name: 'Activer les alertes' })).toBeVisible();
  await press(page, 'Plus tard');
  await title(page, 'On commence où ?');
  expect(await asked(page)).toEqual([]);
});

test('Passer sur un écran classique : Explorer, puis plus jamais. Interrompu : on reprend où l’on était', async ({ page }) => {
  await phone(page, { granted: true });
  await page.goto('/fr/');
  await press(page, 'C’est parti'); await press(page, 'Continuer'); await press(page, 'Voir la collection');
  await relaunch(page);
  await title(page, 'À toi le quartier !');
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
    await expect(guide(page).getByRole('button', { name: 'Passer' })).toBeVisible(); // aucune demande ici : écran classique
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
  test('rappel refusé, ou remis à plus tard : la suite, sans faux succès', async ({ page }) => {
    await phone(page, { os: 'android', notifications: false });
    await page.goto('/fr/');
    await expect(guide(page)).toBeVisible({ timeout: 10_000 });
    await press(page, 'C’est parti'); await press(page, 'Continuer'); await press(page, 'Voir la collection'); await press(page, 'Continuer');
    await expect(guide(page).getByRole('button', { name: 'Plus tard' })).toBeVisible();
    await press(page, 'Activer le rappel');
    await expect(guide(page).getByRole('status')).toContainText('Alertes désactivées.');
    expect(await asked(page)).toEqual(['notifications']);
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
  await phone(page);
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
    if (i === 5) break;
    await page.waitForTimeout(260);
    await page.locator('[data-guide-go]').click();
    if (i === 4) { await expect(guide(page).getByRole('status')).toHaveText('Alertes activées.'); await page.locator('[data-guide-go]').click(); }
  }
});
