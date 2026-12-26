import { test, expect } from '@playwright/test';

// Explorer, « Ouvert maintenant » sans résultat (issue 146) : si seule l'heure bloque, la prochaine ouverture établie et « Voir demain » ;
// si rien ne correspond de toute façon, l'aide à la recherche. Le calcul (pause, férié, jour incertain) est prouvé dans tests/unit/open-status.test.ts.
const NUIT = new Date('2026-12-22T02:00:00Z'); // mardi, 3 h à Bruxelles : tout est fermé

test('trop tard : prochaine ouverture, « Voir demain » garde les critères, le retour rend l’état de départ', async ({ page }) => {
  await page.clock.install({ time: NUIT });
  await page.goto('/fr/explore/?tag=matcha');
  const shown = page.locator('[data-results] > li:not([hidden])'), empty = page.locator('[data-empty]');
  const late = page.locator('[data-empty-late]'), none = page.locator('[data-empty-none]'), tomorrow = page.locator('[data-tomorrow]');
  await expect(shown).not.toHaveCount(0);
  await expect(empty).toBeHidden();
  await page.locator('[data-filter="maintenant"]').click();
  await expect(shown).toHaveCount(0); // aucune adresse fermée parmi les résultats « maintenant »
  await expect(late).toBeVisible();
  await expect(none).toBeHidden();
  await expect(late).toContainText('Aucune ouverture confirmée en ce moment');
  await expect(late).toContainText(/Prochaine ouverture connue : .+, rouvre à \d+\sh/);
  // Le café nommé est de la sélection (matcha) et sa fiche le dit fermé, avec la même reprise.
  const cafe = late.locator('[data-late-cafe]');
  const row = page.locator(`[data-results] > li[data-name="${await cafe.textContent()}"]`);
  expect(JSON.stringify(await row.evaluate((li: HTMLElement) => li.dataset.tags ?? li.dataset.addrs))).toContain('matcha');
  await expect(cafe).toHaveAttribute('href', /^\/fr\/belgique\/[^/]+\/[^/]+\/$/);
  await expect(tomorrow).toHaveText(/^Voir demain, mercredi 23 décembre$/);
  // Minuit passé, écran resté ouvert : « demain » suit la date de Bruxelles.
  await page.clock.setFixedTime(new Date('2026-12-22T23:30:00Z'));
  await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
  await expect(tomorrow).toHaveText(/^Voir demain, jeudi 24 décembre$/);
  await expect(tomorrow).toHaveAttribute('href', '/fr/explore/?tag=matcha&tag=demain');
  // Au clavier : un vrai lien. Demain garde l'envie, sans « maintenant ».
  await tomorrow.focus();
  await page.keyboard.press('Enter');
  await expect(page).toHaveURL(/\/fr\/explore\/\?tag=(demain&tag=matcha|matcha&tag=demain)$/);
  const here = page.locator('[data-explore]').last(); // l'écran quitté reste en mémoire
  await expect(here.locator('[data-active-n]')).toHaveText('Ouvert demain (jeudi 24 décembre), Matcha');
  await expect(here.locator('[data-filter="maintenant"]')).toHaveAttribute('aria-pressed', 'false');
  const kept = here.locator('[data-results] > li:not([hidden])');
  await expect(kept).not.toHaveCount(0);
  expect(await kept.evaluateAll((l) => l.every((li) => JSON.stringify((li as HTMLElement).dataset.tags ?? (li as HTMLElement).dataset.addrs).includes('matcha')))).toBe(true);
  await expect(here.locator('[data-empty]')).toBeHidden();
  // Retour : l'état de départ, filtre « maintenant » compris.
  await page.goBack();
  await expect(page).toHaveURL(/\/fr\/explore\/\?tag=maintenant&tag=matcha$/);
  await expect(page.locator('[data-empty-late]:visible')).toHaveCount(1);
});

test('aucun lieu ne correspond, même sans l’heure : l’aide à la recherche reste, sans « Voir demain »', async ({ page, request }) => {
  await page.clock.install({ time: NUIT });
  await page.goto('/fr/explore/');
  await page.locator('[data-filter="maintenant"]').click();
  await expect(page.locator('[data-empty-late]')).toBeVisible();
  await page.locator('#ex-q').fill('zzzqqq');
  await expect(page.locator('[data-empty-none]')).toBeVisible();
  await expect(page.locator('[data-empty-none]')).toContainText('Aucun café ne correspond.');
  await expect(page.locator('[data-empty-late]')).toBeHidden();
  await expect(page.locator('[data-tomorrow]')).toBeHidden();
  // Sans le filtre « maintenant », une liste vide n'est jamais mise sur le compte de l'heure.
  await page.locator('[data-filter="maintenant"]').click();
  await expect(page.locator('[data-empty-none]')).toBeVisible();
  await expect(page.locator('[data-empty-late]')).toBeHidden();
  // Sans JavaScript : même distinction dans le HTML.
  const html = await (await request.get('/fr/explore/?tag=maintenant&q=zzzqqq')).text();
  expect(html).toMatch(/<p data-empty-late[^>]* hidden/);
  expect(html).not.toMatch(/<p data-empty-none[^>]* hidden/);
  expect(html).toMatch(/<a [^>]*data-tomorrow[^>]* hidden/);
});
