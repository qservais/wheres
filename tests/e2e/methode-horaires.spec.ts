import { expect, test } from '@playwright/test';

// « Comment vérifions-nous les horaires ? » : tout se lit sans JavaScript, et la page emploie les mots réellement affichés ailleurs.
test.use({ javaScriptEnabled: false });
const URL = '/fr/methode/horaires/';

test('la page se lit sans JavaScript, avec sa canonique et les mots de la fiche', async ({ page }) => {
  await page.goto(URL);
  await expect(page.getByRole('heading', { level: 1, name: 'Comment vérifions-nous les horaires ?' })).toBeVisible();
  await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', 'https://wheres.coffee/fr/methode/horaires/');
  await expect(page.locator('.updated')).toHaveText('Mise à jour : 25 décembre 2026');
  const prose = page.locator('article.prose');
  // L'exemple sort de la règle d'ouverture elle-même : pause de midi, puis fermeture proche.
  await expect(prose).toContainText('« Fermé · Rouvre à 13\u202Fh\u202F30 »');
  await expect(prose).toContainText('« Ferme dans 20 min »');
  for (const mot of ['« Horaires à confirmer »', '« Signaler une modification »', '« Horaires vérifiés le… »', '« source »', '« Annoncé par le café »']) await expect(prose).toContainText(mot);
  await expect(prose.getByRole('link', { name: 'Trouver la fiche d\'un café' })).toHaveAttribute('href', '/fr/explore/');
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);
});

test('la fiche, la page ville, les cafés ouverts par jour et la méthode y mènent, et la fiche propose bien le signalement', async ({ page }) => {
  await page.goto('/fr/belgique/liege/8grams-store/');
  await expect(page.locator('.infos').getByRole('link', { name: 'Comment vérifions-nous les horaires ?' })).toHaveAttribute('href', URL);
  await expect(page.getByRole('link', { name: 'Signaler une modification' })).toBeVisible();
  await page.goto('/fr/belgique/liege/');
  await expect(page.locator('.method').getByRole('link', { name: 'Comment vérifions-nous les horaires ?' })).toHaveAttribute('href', URL);
  await page.goto('/fr/belgique/liege/cafes/ouverts-aujourdhui/');
  const viaDay = page.locator('.about').getByRole('link', { name: 'Comment vérifions-nous les horaires ?' });
  await expect(viaDay).toHaveAttribute('href', URL);
  await page.locator('nav.days').getByRole('link', { name: 'Demain' }).click(); // une vue par date
  await expect(page).toHaveURL(/\?jour=\d{4}-\d{2}-\d{2}$/);
  await expect(viaDay).toHaveAttribute('href', URL);
  await page.goto('/fr/methode/');
  await expect(page.getByRole('link', { name: 'Comment vérifions-nous les horaires ?' })).toHaveAttribute('href', URL);
});

test('le sitemap et llms.txt la citent', async ({ request }) => {
  expect(await (await request.get('/sitemap.xml')).text()).toContain('/fr/methode/horaires/</loc>');
  expect(await (await request.get('/llms.txt')).text()).toContain('/fr/methode/horaires/');
});
