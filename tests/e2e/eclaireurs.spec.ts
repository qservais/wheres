import { test, expect, type Page } from '@playwright/test';

// Les Éclaireurs du café : feuille d'une proposition, de la fiche, d'Explorer et de Moi. Invité d'abord ; les tests connectés demandent PASSPORT_COOKIE
// et retirent ce qu'ils envoient. Rien n'est publié ici : les décisions sont testées dans tests/integration/contributions.test.ts.
const cookie = process.env.PASSPORT_COOKIE;
const FICHE = '/fr/belgique/liege/8grams-store/';
const sheet = (page: Page) => page.locator('dialog.ctr-sheet');
const signIn = (page: Page, baseURL: string) => page.context().addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
const noOverflow = (page: Page) => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
async function openFrom(page: Page, path = FICHE) {
  await page.goto(path);
  await page.locator('[data-contrib-open]').first().click();
  await expect(sheet(page).locator('[data-contrib]')).toBeVisible();
}
const shot = async (page: Page, name: string) => { if (process.env.SHOTS) { await page.waitForTimeout(450); await page.screenshot({ path: `${process.env.SHOTS}/${name}.png` }); } };

test('fiche : la feuille s’ouvre sur l’adresse consultée, le retour la referme et rend le focus', async ({ page }) => {
  await openFrom(page);
  const s = sheet(page);
  await expect(s.locator('.ctr-where')).toContainText('8GRAMS');
  await expect(s.locator('[data-contrib-step]')).toHaveCount(7);
  await shot(page, '1-sujets');
  for (const a of await s.locator('.ctr-kinds a').all()) expect((await a.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  const url = page.url();
  await page.goBack();
  await expect(s).toBeHidden();
  expect(page.url()).toBe(url);
  await expect(page.locator('[data-contrib-open]').first()).toBeFocused();
  // Rouverte puis fermée au clavier : l'historique ne garde rien.
  await page.locator('[data-contrib-open]').first().press('Enter');
  await expect(s).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(s).toBeHidden();
  await expect.poll(() => page.evaluate(() => !!history.state?.contrib)).toBe(false);
});

test('horaires : rien de présélectionné, deux créneaux, relecture, puis connexion sans perdre le brouillon', async ({ page }) => {
  await openFrom(page, '/fr/belgique/liege/cafes-ubuntu/');
  const s = sheet(page);
  await s.getByRole('link', { name: /Horaires/ }).first().click();
  await expect(s.locator('[data-day]').first()).toBeVisible();
  expect(await s.locator('input:checked:not([name$="-deux"])').count()).toBe(0);
  await s.locator('[data-day][value="1"]').check();
  const day = s.locator('.ctr-day').nth(1);
  await day.locator('input[value=open]').check();
  await day.locator('[name=j1-o1]').fill('800');
  await day.locator('[name=j1-c1]').fill('12h');
  await expect(day.locator('[name=j1-o1]')).toHaveValue('08:00'); // au format de la page, quelle que soit la langue de l'appareil
  if (!(await day.locator('[name=j1-deux]').isChecked())) await day.locator('.ctr-more').click();
  await day.locator('[name=j1-o2]').fill('13:30');
  await day.locator('[name=j1-c2]').fill('18:00');
  await shot(page, '2-horaires');
  await s.locator('[data-send]').click();
  await expect(s.locator('[data-recap-pane]')).toBeVisible();
  await expect(s.locator('.ctr-recap dl > div')).toHaveCount(1);
  await expect(s.locator('.ctr-recap dd')).toHaveText('Ouvert, 08:00–12:00, 13:30–18:00');
  await shot(page, '3-relecture-invite');
  expect(await noOverflow(page)).toBeLessThanOrEqual(0);
  await s.locator('[data-send]').click();
  await page.waitForURL(/\/connexion\/\?next=/);
  const next = new URL(page.url()).searchParams.get('next')!;
  await page.goto(next);
  await expect(page.locator('[name=j1-o2]')).toHaveValue('13:30');
  await expect(page.locator('[data-day][value="1"]')).toBeChecked();
});

for (const width of [320, 375, 430, 1280]) test(`aucun débordement à ${width} px, sur chaque sujet`, async ({ page }) => {
  await page.setViewportSize({ width, height: 800 });
  await page.goto(FICHE);
  const id = new URL((await page.locator('[data-contrib-open]').first().getAttribute('href'))!, 'https://x').searchParams.get('cafe');
  for (const type of ['hours', 'exception', 'closure', 'address', 'attribute', 'photo', 'other']) {
    await page.goto(`/fr/contribuer/?cafe=${id}&type=${type}&jour=1`);
    await expect(page.locator('[data-contrib-form]')).toBeVisible();
    expect(await noOverflow(page), type).toBeLessThanOrEqual(0);
  }
  await page.goto('/fr/contribuer/?type=new_place&q=Kopi&ville=Li%C3%A8ge');
  await expect(page.locator('[name=nom]')).toHaveValue('Kopi');
  expect(await noOverflow(page)).toBeLessThanOrEqual(0);
});

test('Explorer : une recherche sans résultat se retrouve dans la proposition', async ({ page }) => {
  await page.goto('/fr/explore/?q=zzkopi');
  await page.locator('.ce [data-contrib-open]').scrollIntoViewIfNeeded();
  await shot(page, '4-explorer-vide');
  await page.locator('.ce [data-contrib-open]').click();
  await expect(sheet(page).locator('[name=nom]')).toHaveValue('zzkopi');
});

test('nouveau café : deux étapes qui tiennent sans défiler, retour sans rien perdre, relecture complète', async ({ page }) => {
  await page.goto('/fr/explore/?q=zzkopi');
  await page.locator('.ce [data-contrib-open]').click();
  const s = sheet(page), fits = () => s.evaluate((d) => d.scrollHeight - d.clientHeight);
  await expect(s.locator('[data-send]')).toHaveText('Continuer');
  await expect(s.locator('textarea')).toBeHidden();
  expect(await fits()).toBeLessThanOrEqual(0);
  await shot(page, '5-nouveau-ou');
  await s.locator('[name=ville]').fill('');
  await s.locator('[data-send]').click(); // champ exigé vide : on reste à la première étape
  await expect(s.locator('textarea')).toBeHidden();
  await s.locator('[name=ville]').fill('Liège');
  await s.locator('[name=adresse]').fill('   ');
  await s.locator('[data-send]').click(); // ni adresse ni lien : le serveur refuserait, on le dit tout de suite
  await expect(s.locator('textarea')).toBeHidden();
  await s.locator('[name=lien]').fill('https://example.com/carte');
  await s.locator('[data-send]').click();
  await expect(s.locator('textarea')).toBeVisible();
  await s.getByRole('button', { name: 'Retour' }).click();
  await s.locator('[name=lien]').fill('');
  await s.locator('[name=adresse]').fill('Rue du Test 1');
  await s.locator('[data-send]').click();
  await expect(s.locator('[name=nom]')).toBeHidden();
  await expect(s.locator('[data-send]')).toHaveText('Vérifier');
  await s.locator('textarea').fill('Bon filtre');
  expect(await fits()).toBeLessThanOrEqual(0);
  await shot(page, '6-nouveau-pourquoi');
  await s.getByRole('button', { name: 'Retour' }).click();
  await expect(s.locator('[name=adresse]')).toHaveValue('Rue du Test 1');
  await s.locator('[data-send]').click();
  await expect(s.locator('textarea')).toHaveValue('Bon filtre');
  await s.locator('[data-send]').click();
  await expect(s.locator('.ctr-recap dd')).toHaveText(['zzkopi', 'Liège', 'Rue du Test 1', 'Bon filtre']);
  await s.getByRole('button', { name: 'Modifier' }).click();
  await expect(s.locator('[name=nom]')).toBeVisible();
});

test.describe('membre', () => {
  test.describe.configure({ mode: 'serial' }); // un seul compte : deux tests à la fois se mélangeraient dans le suivi
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.beforeEach(async ({ page, baseURL }) => signIn(page, baseURL!));

  test('panne de réseau : rien n’est perdu ; second essai, suivi, retrait', async ({ page }) => {
    await openFrom(page);
    const s = sheet(page), word = `Sonnette à gauche ${Date.now()}`;
    await s.getByRole('link', { name: /Autre/ }).click();
    await s.locator('textarea').fill(word);
    await s.locator('[data-send]').click();
    await expect(s.locator('[data-recap-pane]')).toBeVisible();
    await page.route('**/api/contributions/', (r) => r.abort());
    await s.locator('[data-send]').click();
    await expect(s.locator('[data-error]')).toHaveText(/pas partie/);
    await expect(s.locator('.ctr-recap dd')).toHaveText(word);
    await shot(page, '5-erreur');
    await page.unroute('**/api/contributions/');
    await s.locator('[data-send]').click();
    await expect(s.locator('[data-sent] h2')).toBeFocused();
    await shot(page, '6-recu');
    await s.getByRole('link', { name: 'Mes contributions' }).click();
    await page.waitForURL(/\/profil\/contributions\//);
    const first = page.locator('.mc-list li').first();
    await expect(first).toContainText('En attente');
    await shot(page, '7-suivi');
    await first.getByRole('button', { name: /Retirer/ }).click();
    await expect(page.locator('.mc-list li').first()).toContainText('Retirée');
  });

  test('nouveau café : une fiche ressemblante se montre avant l’envoi, et se laisse contredire', async ({ page }) => {
    await page.goto('/fr/profil/contributions/');
    await page.locator('[data-contrib-open]').click();
    const s = sheet(page);
    await s.locator('[name=nom]').fill('8grams');
    await s.locator('[name=ville]').fill('Liège');
    await s.locator('[name=adresse]').fill('Rue du Test 1');
    await s.locator('[data-send]').click();
    await s.locator('[data-send]').click();
    await s.locator('[data-send]').click(); // où, pourquoi, relecture
    await expect(s.locator('[data-match] li').first()).toContainText('8GRAMS');
    await expect(s.locator('[data-send]')).toHaveText(/autre adresse/i);
    await shot(page, '8-ressemblant');
    await s.locator('[data-send]').click();
    await expect(s.locator('[data-sent]')).toBeVisible();
    await page.goto('/fr/profil/contributions/');
    await page.locator('.mc-list li').first().getByRole('button', { name: /Retirer/ }).click();
    await expect(page.locator('.mc-list li').first()).toContainText('Retirée');
  });

  test('réglage : la question du ticket se coupe et se rallume', async ({ page }) => {
    await page.goto('/fr/profil/parametres/');
    const box = page.locator('input[type=checkbox][name=visitQuestions]');
    await expect(box).toBeChecked();
    for (const on of [false, true]) {
      await box.setChecked(on, { force: true });
      await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
      await expect(page.getByText('Préférences enregistrées.')).toBeVisible();
      expect(await box.isChecked()).toBe(on);
    }
  });

  test('planche : Les Éclaireurs, huit objectifs avec leur progression', async ({ page }) => {
    await page.goto('/fr/passport/planche/?vue=a-gagner');
    const group = page.locator('section', { has: page.getByRole('heading', { name: 'Les Éclaireurs' }) }).last();
    await group.scrollIntoViewIfNeeded();
    await expect(group.locator('li')).toHaveCount(8);
    await shot(page, '9-planche');
  });
});
