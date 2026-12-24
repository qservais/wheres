import { SCANNER } from '../../src/lib/features';
import { test, expect } from '@playwright/test';

// Passeport V7 : tableau de bord + écrans dédiés (planche, journal, portefeuille, document), Moi et Paramètres.
// Les anciennes ancres du passeport et du profil mènent toujours au bon endroit. Session locale dans PASSPORT_COOKIE.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale pour le passeport');

test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
});

test('tableau de bord dans l’ordre : ville, chiffres, à portée de main, stickers, villes, liens', async ({ page }) => {
  await page.goto('/fr/passport/');
  const heads = await page.locator('main h2').allTextContents();
  const idx = (re: RegExp) => heads.findIndex((h) => re.test(h));
  expect(idx(/portée de main/i)).toBeGreaterThan(-1);
  expect(idx(/Cette semaine/i)).toBeGreaterThan(-1);
  expect(idx(/Cette semaine/i)).toBeLessThan(idx(/portée de main/i));
  expect(idx(/portée de main/i)).toBeLessThan(idx(/Mes stickers/i));
  expect(idx(/Mes stickers/i)).toBeLessThan(idx(/Mes villes/i));
  await expect(page.getByRole('link', { name: /Continuer à explorer/ })).toBeVisible();
  await expect(page.getByRole('link', { name: /Mes cafés/ })).toBeVisible();
  await expect(page.getByRole('link', { name: /Mon journal/ }).first()).toBeVisible();
});

test('« Cette semaine » : la série en semaines réelles et la quête, sans compte à rebours', async ({ page }) => {
  await page.goto('/fr/passport/');
  const week = page.locator('[data-week]');
  const n = Number(await week.locator('[data-streak]').getAttribute('data-streak'));
  await expect(week.locator('[data-streak]')).toHaveText(n > 0 ? new RegExp(`^${n} semaines?$`) : 'Pas de série en cours');
  // Validée ou pas encore : l'un des deux états, dit calmement (« avant dimanche » est la vraie échéance).
  await expect(week).toContainText(/Semaine validée|avant dimanche|cette semaine en lance une/);
  await expect(week).not.toContainText(/\d\s*(h|min|jours?)\b|plus que|vite|dernière chance/i);
  // Quête de la semaine : une consigne, puis soit le lien vers les cafés qui comptent (cible de 44 px), soit l'état réussi.
  const quest = week.locator('[data-quest]');
  await expect(quest.locator('.q-label')).toHaveText(/^(Tamponne|Retourne) .+\.$/);
  if (await quest.getAttribute('data-quest') === 'done') await expect(quest).toContainText('Réussie');
  else {
    const link = quest.getByRole('link', { name: /Voir les cafés qui comptent|Voir mes cafés|Explorer/ });
    await expect(link).toHaveAttribute('href', /^\/fr\/(explore\/|passport\/journal\/\?vue=cafes)/);
    expect((await link.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(quest).toContainText('avant dimanche soir');
  }
});

test('relevé de woffees : la Couronne du comptoir est nommée, pas affichée comme une visite', async ({ page }) => {
  await page.goto('/fr/passport/portefeuille/#releve');
  await expect(page.locator('#releve').getByText(/^Couronne du comptoir/)).toBeVisible();
});

const legacy: [string, RegExp, string][] = [
  ['carnet', /\/fr\/passport\/#carnet$/, '#carnet'],
  ['visas', /\/fr\/passport\/#visas$/, '#visas'],
  ['journal', /\/passport\/journal\/$/, '#journal'],
  ['historique', /\/passport\/journal\/$/, '#journal'],
  ['collection', /\/passport\/planche\/$/, '#planche'],
  ['stickers', /\/passport\/planche\/$/, '#planche'],
  ['planche', /\/passport\/planche\/#planche$/, '#planche'],
  ['woffees', /\/passport\/portefeuille\/#woffees$/, '#woffees'],
  ['releve', /\/passport\/portefeuille\/#releve$/, '#releve'],
  ['couverture', /\/passport\/document\/#couverture$/, '#couverture'],
  ['identite', /\/passport\/document\/#identite$/, '#identite'],
];
for (const [hash, url, shown] of legacy) {
  test(`ancienne ancre #${hash}`, async ({ page }) => {
    await page.goto(`/fr/passport/#${hash}`);
    await expect(page).toHaveURL(url);
    await expect(page.locator(shown)).toBeVisible();
  });
}

test('planche : Tout / Obtenus / À gagner, une seule tuile mystère, rien de secret', async ({ page }) => {
  const seg = page.getByRole('navigation', { name: 'Filtrer la planche' }).getByRole('link');
  await page.goto('/fr/passport/planche/');
  await expect(seg).toHaveText(['Tout', 'Obtenus', 'À gagner']);
  await expect(seg.and(page.locator('[aria-current]'))).toHaveText('Tout');
  await expect(page.locator('.mystery')).toHaveCount(1);
  await seg.filter({ hasText: 'Obtenus' }).click();
  await expect(page).toHaveURL(/filtre=obtenus/);
  await expect(page.getByRole('heading', { name: 'À gagner' })).toHaveCount(0);
  await expect(page.locator('.mystery')).toHaveCount(0);
  await seg.filter({ hasText: 'À gagner' }).click();
  await expect(page.getByRole('heading', { name: 'Obtenus' })).toHaveCount(0);
  await expect(page.getByRole('heading', { name: 'Boutique' })).toHaveCount(0);
  await expect(page.locator('.mystery')).toHaveCount(1);
  // Avant acquisition, aucune image privée référencée hors /api/scc.
  expect(await page.locator('img[src*="/secret"], img[src*="private"]').count()).toBe(0);
});

test('journal : filtres en URL, « Mes cafés » avec nombre de passages', async ({ page }) => {
  await page.goto('/fr/passport/journal/?statut=confirmed');
  await expect(page.locator('select[name=statut]')).toHaveValue('confirmed');
  await page.goto('/fr/passport/journal/?vue=cafes');
  await expect(page.getByRole('heading', { name: 'Mes cafés', level: 1 })).toBeVisible();
});

test('planche : un sticker obtenu a un liseré, même crème sur papier crème', async ({ page }) => {
  await page.goto('/fr/passport/planche/');
  const art = page.locator('.stuck .badge-stamp').first();
  await expect(art).toBeVisible();
  expect((await art.evaluate((el) => getComputedStyle(el).filter)).match(/drop-shadow/g)).toHaveLength(4);
});

test('Moi : rouage 44 × 44 vers Paramètres, pas de seconde planche ni de gros solde', async ({ page }) => {
  await page.goto('/fr/profil/');
  const gear = page.getByRole('link', { name: 'Paramètres' });
  const box = (await gear.boundingBox())!;
  expect(box.width).toBeGreaterThanOrEqual(44);
  expect(box.height).toBeGreaterThanOrEqual(44);
  await expect(page.getByRole('heading', { name: 'Mes adresses' })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Mon club' })).toBeVisible();
  await expect(page.locator('[role=tablist]')).toHaveCount(0);
  await gear.click();
  await expect(page).toHaveURL(/\/fr\/profil\/parametres\/$/);
  for (const s of ['Identité', 'Préférences', 'Confidentialité', 'Données & compte']) await expect(page.getByText(s, { exact: true }).first()).toBeVisible();
  await expect(page.getByRole('link', { name: /Exporter mes données/ })).toBeVisible();
  await expect(page.getByRole('button', { name: /Se déconnecter/ })).toBeVisible();
});

test('anciens onglets du profil → Paramètres, ancre conservée', async ({ page }) => {
  await page.goto('/fr/profil/#public');
  await expect(page).toHaveURL(/\/profil\/parametres\/#public$/);
  await expect(page.locator('#public')).toBeVisible();
});

test('préférences : enregistrement par section', async ({ page }) => {
  await page.goto('/fr/profil/parametres/');
  await page.locator('#prefs').getByRole('button').click();
  await expect(page.locator('#prefs [role=status].msg')).toHaveText(/Préférences enregistrées/);
  await expect(page.locator('#identite [role=status]')).toHaveCount(0);
});

test('aucun débordement horizontal, de 320 à 1440 px', async ({ page }) => {
  for (const w of [320, 390, 430, 768, 1024, 1440]) {
    await page.setViewportSize({ width: w, height: 900 });
    for (const p of ['passport/', 'passport/planche/', 'passport/journal/', 'passport/portefeuille/', 'passport/document/', 'profil/', 'profil/parametres/']) {
      await page.goto(`/fr/${p}`);
      expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), `${p} @${w}`).toBeLessThanOrEqual(0);
    }
  }
});

test('raccourci scanner de l’en-tête : ouvre le dialogue, focus rendu à la fermeture', async ({ page }) => {
  test.skip(!SCANNER, 'scanner mis de côté (lib/features)');
  await page.goto('/fr/explore/');
  const open = page.locator('header [data-scan-open]');
  await expect(open).toHaveAccessibleName('Scanner un tampon');
  await open.click();
  await expect(page.locator('[data-scanner]')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('[data-scanner]')).toBeHidden();
  await expect(open).toBeFocused();
});
