import { test, expect, type Page } from '@playwright/test';

// Prototype privé « Le café d'après » (issue 153), servi en dev seulement, sur des personnes et des comptoirs fictifs (src/lib/cafe-dapres-demo.ts).
// La chaîne est prouvée dans tests/unit/cafe-dapres.test.ts ; ici, ce qu'on lit en fiche et en story, et ce qui disparaît sans autorisation.
const URL = '/fr/dev/cafe-dapres/';
const step = (page: Page, id: string) => page.locator(`[data-step="${id}"]`);
const fits = async (page: Page) => expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);

test('trois portraits qui se passent le relais, en fiche puis en story', async ({ page }) => {
  await page.goto(URL);
  await expect(page.locator('[data-demo]')).toContainText('fictifs');
  await expect(page.locator('[data-chain] li')).toHaveCount(4);
  await expect(page.locator('[data-chain] li').last()).toHaveText('Fin de la série');
  await expect(page.locator('[data-steps] > li')).toHaveCount(3);
  await expect(step(page, 'a').locator('[data-pick]')).toHaveText('Son jour de congé : un filtre du moment chez Comptoir Bravo');
  await expect(step(page, 'a')).toContainText('Démo fictive');
  await expect(step(page, 'a').locator('[data-say]')).toBeVisible();
  await expect(step(page, 'a').locator('[data-portrait]')).toContainText('crédit à venir');
  await expect(step(page, 'a').locator('[data-after] a')).toHaveAttribute('href', '#portrait-b');
  await expect(step(page, 'c').locator('[data-after]')).toHaveText('Fin de la série');
  await expect(page.locator('[data-sheet]')).toHaveCount(3);

  await page.locator('[data-vue] a', { hasText: 'En story' }).click();
  await expect(page).toHaveURL(/vue=story/);
  const story = page.locator('[data-apres]').last();
  await expect(story.locator('[data-vue] [aria-current]')).toHaveText('En story');
  await expect(story.locator('[data-step="b"] [data-pick]')).toHaveText('Son jour de congé : un cortado chez Comptoir Charlie');
  // Le titre se lit sur l'aplat : même couleur que le reste du texte, pas celle du fond.
  expect(await story.locator('[data-step="b"] article').evaluate((a) => { const t = getComputedStyle(a.querySelector('[data-pick]')!).color, c = getComputedStyle(a); return t === c.color && t !== c.backgroundColor; })).toBe(true);
  // Une story est plus haute que large ; sans hauteur fixe ni overflow, un texte long agrandit le cadre.
  const box = (await story.locator('[data-step="b"] article').boundingBox())!;
  expect(box.height / box.width).toBeGreaterThanOrEqual(16 / 9 - 0.01);
});

test('refus de citation, photo indisponible, étape retirée, aucun accord : rien ne comble le manque', async ({ page }) => {
  await page.goto(`${URL}?cas=refus`);
  await expect(step(page, 'a').locator('[data-say]')).toHaveCount(0);
  await expect(step(page, 'a')).not.toContainText('«');
  await expect(step(page, 'a').locator('[data-pick]')).toContainText('Comptoir Bravo');
  await expect(step(page, 'b').locator('[data-say]')).toBeVisible();
  await expect(page.locator('[data-todo]')).toContainText('Citation · Alix : refusé');
  await expect(page.locator('[data-sheet="a"]')).not.toContainText('Je ne choisis');

  await page.goto(`${URL}?cas=photo`);
  await expect(step(page, 'b').locator('[data-portrait]')).toHaveCount(0);
  await expect(step(page, 'b').locator('img')).toHaveCount(0);
  await expect(step(page, 'b')).not.toContainText('crédit');
  await expect(step(page, 'a').locator('[data-portrait]')).toBeVisible();

  await page.goto(`${URL}?cas=retrait`);
  await expect(page.locator('[data-steps] > li')).toHaveCount(2);
  await expect(step(page, 'b')).toHaveCount(0);
  await expect(step(page, 'a')).toContainText('1/2');
  await expect(step(page, 'a').locator('[data-after]')).toHaveText('La série continue chez Comptoir Charlie, avec Carmen');
  await expect(page.locator('[data-sheet="b"] [data-auth="refus"]')).toHaveText('Refusé');
  await expect(page.locator('[data-cited]')).toHaveText('Comptoir Bravo reste cité par Alix, sans portrait : à trancher avec ce comptoir');

  await page.goto(`${URL}?cas=vide&vue=story`);
  await expect(page.locator('[data-none]')).toContainText('Aucune étape n’a d’accord de diffusion');
  await expect(page.locator('[data-steps]')).toHaveCount(0);
  await expect(page.locator('[data-todo] li')).toHaveCount(9);

  // Un cas inventé retombe sur la démonstration complète.
  await page.goto(`${URL}?cas=constructor`);
  await expect(page.locator('[data-steps] > li')).toHaveCount(3);
});

for (const width of [320, 390]) {
  test(`${width} px : fiche et story, chaque cas, rien ne déborde`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    for (const u of [URL, `${URL}?vue=story`, `${URL}?cas=refus&vue=story`, `${URL}?cas=photo`, `${URL}?cas=retrait&vue=story`, `${URL}?cas=vide`]) {
      await page.goto(u);
      await expect(page.locator('[data-demo]')).toBeVisible();
      await fits(page);
    }
  });
}
