import { test, expect, type Page } from '@playwright/test';

// Prototype privé « Mon Liège en 3 cafés » (issue 152), servi en dev seulement, sur des horaires de démonstration figés (src/lib/selection-demo.ts).
// Les règles (trois adresses distinctes, horaire relu à l'ouverture, révocation) sont prouvées dans tests/unit/selection.test.ts ; ici, ce qu'on voit.
const URL = '/fr/dev/mon-liege/';
// Les noms les plus longs du guide, avec accents, dièse et parenthèses, et l'adresse la plus longue.
const LONG = 'a=constantin-cafe-cathedrale&ma=calme&b=torrefactory-mediacite&mb=emporter&c=utamu-coffee-n-pastries&mc=douceurs&dessin=liege';
const fits = async (page: Page) => expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
const card = (page: Page) => page.locator('[data-carte]').last();

test('trois choix, rien de présélectionné, pas de doublon, aperçu exact, remplacement', async ({ page }) => {
  await page.goto(URL);
  await expect(page.locator('[data-demo]')).toContainText('horaires de démonstration');
  const form = page.locator('[data-form]');
  for (const n of ['a', 'ma', 'b', 'mb', 'c', 'mc', 'dessin']) await expect(form.locator(`[name=${n}]`)).toHaveValue('');
  await expect(page.locator('[data-carte]')).toHaveCount(0); // pas de carte avant trois choix

  await form.locator('[name=a]').selectOption('grain-liege');
  // L'adresse prise ne se choisit plus ailleurs ; deux adresses d'une même maison restent deux cafés.
  await expect(form.locator('[name=b] option[value=grain-liege]')).toBeDisabled();
  await expect(form.locator('[name=b] option[value=get-your-mug-carmes]')).toBeEnabled();
  await form.locator('[name=ma]').selectOption('filtre');
  await form.locator('[name=b]').selectOption('get-your-mug-carmes');
  await form.locator('[name=mb]').selectOption('papoter');
  await form.locator('[name=c]').selectOption('get-your-mug-guillemins');
  await form.locator('[name=mc]').selectOption('emporter');
  await form.locator('[name=dessin]').selectOption('liege');
  await form.getByRole('button', { name: 'Prévisualiser' }).click();

  await expect(card(page).locator('li')).toHaveCount(3);
  await expect(card(page)).toContainText('Mon Liège en 3');
  await expect(card(page).locator('header img')).toHaveAttribute('src', '/brand/city-stamps/liege.svg');
  await expect(card(page).locator('li').first()).toContainText('Pour le café filtre');
  await expect(card(page).locator('li').nth(1)).toContainText('Rue des Carmes 17');
  await expect(card(page).locator('li img').first()).toHaveAttribute('src', /^\/media\//); // la photo publique du guide
  // L'aperçu de l'auteur est une image en puissance : ni lien, ni horaire.
  await expect(card(page).locator('a')).toHaveCount(0);
  await expect(card(page).locator('[data-open-status]')).toHaveCount(0);

  // Remplacer la deuxième : les deux autres ne sont plus proposées, et restent en place.
  await page.locator('[data-replace=b]').last().click();
  const one = page.locator('[data-form]').last();
  await expect(one.locator('fieldset')).toHaveCount(1);
  await expect(one.locator('[name=b] option[value=grain-liege]')).toHaveCount(0);
  await expect(one.locator('[name=b] option[value=get-your-mug-guillemins]')).toHaveCount(0);
  await one.locator('[name=b]').selectOption('kawa-liege');
  await one.getByRole('button', { name: 'Prévisualiser' }).click();
  await expect(card(page).locator('h2')).toHaveText(['Grain', 'KAWA', 'Get Your Mug (rue des Guillemins)']);
  await expect(card(page).locator('li').nth(1)).toContainText('Pour papoter'); // le motif suit sa ligne
});

test('un doublon ou une adresse inventée dans l’adresse de la page ne donne pas de carte', async ({ page }) => {
  await page.goto(`${URL}?${LONG.replace('b=torrefactory-mediacite', 'b=constantin-cafe-cathedrale')}`);
  await expect(page.locator('[data-error]')).toHaveText('Choisis trois adresses différentes.');
  await expect(page.locator('[data-carte]')).toHaveCount(0);
  await page.goto(`${URL}?${LONG.replace('utamu-coffee-n-pastries', 'nulle-part')}`);
  await expect(page.locator('[data-error]')).toContainText('n’existe pas');
  await expect(page.locator('[data-carte]')).toHaveCount(0);
});

test('partager, ouvrir sans compte, horaire qui change, fermeture, révocation, lien invalide', async ({ page }) => {
  await page.goto(`${URL}?${LONG}`);
  await page.locator('[data-share]').click();
  const shared = page.locator('[data-shared]').last();
  await expect(shared).toContainText('ce prototype n’envoie rien et ne crée aucun lien public');
  await expect(shared).toContainText('toute personne qui l’a peut l’ouvrir');
  await expect(shared).toContainText('Une image déjà envoyée reste copiable');

  // Côté destinataire : pas de session, la bonne fiche par adresse, l'horaire du moment.
  await shared.locator('[data-as-guest]').click();
  await expect(page.getByRole('heading', { level: 1 }).last()).toHaveText('Trois cafés choisis pour toi');
  expect((await page.context().cookies()).filter((c) => /session/i.test(c.name))).toEqual([]);
  await expect(card(page).locator('[data-open-text]')).toHaveText(Array(3).fill(/^Ouvert jusqu’à 18\sh$/));
  for (const slug of ['constantin-cafe-cathedrale', 'torrefactory-mediacite', 'utamu-coffee-n-pastries'])
    await expect(card(page).locator(`li[data-slug=${slug}] a`)).toHaveAttribute('href', `/fr/belgique/liege/${slug}/`);
  // Le nom est la seule cible qui ouvre la fiche : 44 px au moins.
  for (const a of await card(page).locator('h2 a').all()) expect((await a.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  // Rien de privé : pas de nom d'auteur, pas de date de visite ; la page ne se référence pas et n'a pas d'image de partage à elle.
  await expect(page.locator('meta[name=robots]')).toHaveAttribute('content', 'noindex, nofollow');
  await expect(page.locator('meta[name=description]')).toHaveAttribute('content', 'Prototype privé, données de démonstration.');
  await expect(page.locator('meta[property="og:image"]')).toHaveAttribute('content', /og-default/);
  await expect(page).toHaveTitle(/^Prototype : mon Liège en 3 cafés/);

  // Le guide change après la création du lien : la même adresse de page dit autre chose.
  await page.locator('[data-apres=horaires]').last().click();
  await expect(card(page).locator('[data-open-text]').first()).toHaveText(/^Fermé · Rouvre demain à 9\sh$/);
  await page.locator('[data-apres=fermeture]').last().click();
  const closed = card(page).locator('li').nth(1);
  await expect(closed).toHaveAttribute('data-gone', 'closed');
  await expect(closed).toContainText('Cette adresse a fermé.');
  await expect(closed.locator('[data-open-status]')).toHaveCount(0);
  await expect(card(page).locator('[data-open-text]')).toHaveCount(2);

  // La fiche s'ouvre sans compte.
  await card(page).locator('li[data-slug=utamu-coffee-n-pastries] a').click();
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\/utamu-coffee-n-pastries\/$/, { timeout: 20_000 }); // première compilation de la fiche en dev
  await expect(page.getByRole('heading', { level: 1 }).last()).toContainText('UTAMU');

  // L'auteur révoque : il le lit, et le destinataire ne voit plus rien de la sélection.
  await page.goto(`${URL}?${LONG}&partage=1`);
  // Un détour par la carte postale seule ne fait pas perdre le lien ni sa révocation.
  await page.locator('[data-card-only]').click();
  await page.locator('[data-back]').last().click();
  await page.locator('[data-revoke]').last().click();
  const revoked = page.locator('[data-shared]').last();
  await expect(revoked).toContainText('Lien révoqué');
  await expect(revoked).toContainText('Une image déjà envoyée, elle, reste chez lui');
  await revoked.locator('[data-as-guest]').click();
  await expect(page.locator('[data-gone]').last()).toBeVisible();
  await expect(page.getByRole('heading', { level: 1 }).last()).toHaveText('Ce lien n’existe pas ou n’est plus partagé');
  await expect(page.locator('[data-carte]:visible')).toHaveCount(0);
  await expect(page.locator('main:visible')).not.toContainText('Constantin');

  // Un lien inventé reçoit la même réponse qu'un lien révoqué.
  await page.goto(`${URL}?vue=invite&a=nulle-part&ma=filtre&b=x&mb=filtre&c=y&mc=filtre&dessin=liege`);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Ce lien n’existe pas ou n’est plus partagé');
  await expect(page.locator('[data-carte]')).toHaveCount(0);
});

for (const width of [320, 390]) {
  test(`${width} px : noms longs et accents, rien ne déborde`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    for (const u of ['', `?${LONG}`, `?${LONG}&changer=b`, `?${LONG}&partage=1`, `?${LONG}&partage=1&revoque=1`, `?${LONG}&vue=carte`, `?${LONG}&vue=invite&apres=fermeture`, `?${LONG}&vue=invite&revoque=1`]) {
      await page.goto(URL + u);
      await expect(page.locator('[data-demo]')).toBeVisible();
      await fits(page);
    }
    await page.goto(`${URL}?${LONG}&vue=invite`);
    await expect(card(page).locator('h2').first()).toHaveText('Constantin Café #2 (rue de la Cathédrale)');
    await expect(card(page).locator('li').nth(1)).toContainText('Boulevard Raymond Poincaré 7 (Médiacité, rez-de-chaussée)');
    // Rien n'est rogné : chaque ligne tient dans la carte.
    expect(await card(page).evaluate((c) => [...c.querySelectorAll('h2, p')].every((e) => e.scrollWidth <= e.clientWidth + 1))).toBe(true);
  });
}
