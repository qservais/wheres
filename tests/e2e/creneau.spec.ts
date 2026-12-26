import { test, expect, type Page } from '@playwright/test';

// Prototype privé « On se voit demain ? » (issue 150), servi en dev seulement, sur des horaires de démonstration figés (src/lib/creneau-demo.ts).
// Le calcul (pause, plages contiguës, férié, minuit) est prouvé dans tests/unit/creneau.test.ts ; ici, ce qu'on voit et ce qu'on garde.
const URL = '/fr/dev/creneau/';
const at = (jour: string, debut: string, more = '') => `${URL}?jour=${jour}&debut=${debut}&duree=60${more}`;
const picks = (page: Page) => page.locator('[data-picks] > li');
const slugs = (page: Page) => picks(page).evaluateAll((l) => l.map((li) => (li as HTMLElement).dataset.slug));
const fits = async (page: Page) => expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);

test('« Quand ? » : rien de présélectionné, l’intervalle complet, trois suggestions puis « Tout voir », le retour garde le choix', async ({ page }) => {
  await page.goto(URL);
  await expect(page.locator('[data-demo]')).toContainText('horaires de démonstration');
  await page.locator('[data-quand]').click();
  const form = page.locator('[data-form]');
  for (const n of ['jour', 'debut', 'duree']) await expect(form.locator(`[name=${n}]`)).toHaveValue('');
  await expect(form.locator('[name=mode]:checked')).toHaveCount(0);
  await form.locator('[name=jour]').selectOption('2026-12-31');
  await form.locator('[name=debut]').selectOption('14:00');
  await expect(form.locator('[data-whole]')).toHaveText('');
  await form.locator('[name=duree]').selectOption('60');
  await expect(form.locator('[data-whole]')).toHaveText(/^Demain, jeudi 31 décembre, de 14\sh à 15\sh$/);
  await form.locator('.mode', { hasText: 'S’asseoir' }).click();
  await form.getByRole('button', { name: 'Voir les cafés' }).click();

  await expect(page.locator('[data-when]')).toHaveText(/^Demain, jeudi 31 décembre, de 14\sh à 15\sh$/);
  await expect(picks(page)).toHaveCount(3);
  // Assis : ni l'adresse qui ferme à 14 h 30, ni celle en pause, ni l'autre adresse de la même maison, ni boutique, ni comptoir à emporter.
  const asked = await slugs(page);
  for (const s of ['darius-cafe', 'kawa-liege', 'get-your-mug-guillemins', '8grams-store', 'corta-coffee']) expect(asked).not.toContain(s);
  await expect(picks(page).first()).toContainText(/Ouvert de \d+\sh( \d+)? à \d+\sh( \d+)? · Pour toute ta pause/);
  await expect(picks(page).first().locator('img').first()).toHaveAttribute('src', /^\/media\//); // la photo du guide
  await expect(page.locator('[data-unknown]')).toContainText('Joie');
  await expect(page.locator('[data-unknown]')).toContainText('On ne sait pas si on peut y consommer sur place');
  await fits(page);

  await page.locator('[data-all]').click();
  await expect(picks(page)).toHaveCount(5);
  expect(await slugs(page)).toEqual(expect.arrayContaining(['grain-liege', 'cafes-ubuntu', 'posi-liege', 'get-your-mug-carmes', 'le-cappuccino-1971']));
  await expect(page.locator('[data-all]')).toHaveCount(0);

  // Aperçu de « Proposer ce café » : rien ne part.
  await picks(page).first().locator('[data-propose]').click();
  await expect(page.locator('[data-preview]')).toContainText(/On se voit jeudi 31 décembre de 14\sh à 15\sh chez /);
  await expect(page.locator('[data-preview]')).toContainText('ce prototype n’envoie rien');
  await fits(page);

  // La fiche, puis retour : le même créneau, les mêmes cafés.
  const before = page.url();
  await picks(page).first().locator('a.hit').click();
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\/[^/]+\/$/);
  await page.goBack();
  await expect(page).toHaveURL(before);
  await expect(page.locator('[data-creneau]').last().locator('[data-when]')).toHaveText(/de 14\sh à 15\sh$/);
  // « Modifier » rouvre le choix déjà rempli.
  await page.locator('[data-creneau]').last().locator('[data-edit]').click();
  const again = page.locator('[data-form]').last();
  await expect(again.locator('[name=debut]')).toHaveValue('14:00');
  await expect(again.locator('[name=mode]:checked')).toHaveValue('assis');
});

test('zéro, une seule, férié incertain, minuit', async ({ page }) => {
  await page.goto(at('2026-12-31', '06:00'));
  await expect(page.locator('[data-none]')).toContainText('Aucune adresse ne couvre tout ce créneau');
  await expect(picks(page)).toHaveCount(0);
  await expect(page.locator('[data-all]')).toHaveCount(0);

  await page.goto(at('2026-12-31', '07:00'));
  expect(await slugs(page)).toEqual(['posi-liege']);
  await expect(page.locator('[data-all]')).toHaveCount(0);

  // 1er janvier : seul le café qui a annoncé ses heures est proposé, les autres sont à vérifier, jamais donnés fermés ni ouverts.
  await page.goto(at('2027-01-01', '14:00'));
  expect(await slugs(page)).toEqual(['grain-liege']);
  await expect(picks(page)).toContainText(/Ouvert de 11\sh à 16\sh/);
  await expect(page.locator('[data-unknown] li', { hasText: 'Horaires à confirmer ce jour-là' })).not.toHaveCount(0);

  await page.goto(at('2027-01-03', '23:30'));
  expect(await slugs(page)).toEqual(['chez-moi-cafe-bar']);
  await expect(page.locator('[data-when]')).toHaveText(/de 23\sh\s30 à 0\sh\s30$/);
  await expect(picks(page)).toContainText(/Ouvert de 18\sh à 1\sh/);

  // Un créneau inventé ne donne pas de résultat : on revient au choix.
  await page.goto(`${URL}?jour=2031-01-01&debut=14:00&duree=60`);
  await expect(page.locator('[data-form]')).toBeVisible();
  await expect(picks(page)).toHaveCount(0);
});

for (const width of [320, 390]) {
  test(`${width} px : avec et sans résultat, rien ne déborde`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    for (const u of [URL, `${URL}?quand=1`, at('2026-12-31', '14:00', '&mode=assis&tout=1&proposer=grain-liege'), at('2026-12-31', '06:00')]) {
      await page.goto(u);
      await expect(page.locator('[data-demo]')).toBeVisible();
      await fits(page);
    }
  });
}
