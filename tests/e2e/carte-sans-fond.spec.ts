import { test, expect, type Page } from '@playwright/test';
import { pick } from '../helpers/filters';

// Issue 148 : sans fond de carte, on retrouve quand même l'adresse d'un café et on part. Trois pannes, simulées séparément.
const TILES = /tiles\.openfreemap\.org/;
const shownCards = (page: Page) => page.locator('[data-ribbon] > li:not([hidden])');
const ready = (page: Page) => expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });

test('fond absent pour de bon : cafés posés, rue et numéro, « Y aller », puis retour du réseau', async ({ page }) => {
  let fail = true;
  await page.route(TILES, (r) => (fail ? r.abort() : r.continue()));
  await page.goto('/fr/carte/?tag=matcha');
  await ready(page); // les cafés sont là même si le fond ne vient jamais
  const root = page.locator('[data-carte]');
  await expect(root).toHaveAttribute('data-fond', 'absent', { timeout: 20_000 });
  await expect(page.locator('[data-hint]')).toContainText('Le fond de carte ne répond pas');
  // Une panne de carte n'est pas une liste vide.
  await expect(shownCards(page)).toHaveCount(13);
  await expect(page.locator('[data-empty]')).toBeHidden();

  const card = shownCards(page).first();
  await expect(card.locator('.ad')).toBeVisible();
  await expect(card.locator('.ad')).toHaveText(/\d/); // rue et numéro
  await expect(card.locator('.qt')).toBeHidden();
  await expect(card.locator('.nm a')).toHaveAttribute('href', /\/fr\/.+\/.+\/.+\//);

  // Itinéraire puis retour : les critères et le café choisi restent.
  await card.locator('[data-card]').click({ position: { x: 40, y: 40 } });
  await expect(card.locator('[data-card]')).toHaveAttribute('aria-current', 'true');
  await card.getByRole('button', { name: 'Y aller' }).click();
  const sheet = card.locator('[popover]');
  await expect(sheet).toBeVisible();
  await expect(sheet.locator('a').first()).toHaveAttribute('href', /^(https?|maps|geo):/);
  await page.keyboard.press('Escape');
  await expect(sheet).toBeHidden();
  expect(page.url()).toContain('tag=matcha');
  await expect(card.locator('[data-card]')).toHaveAttribute('aria-current', 'true');

  // Le réseau revient : le fond se recharge seul, sans seconde carte ni recadrage, et le quartier reprend sa place.
  await page.waitForFunction(() => !(window as unknown as { __carte: import('maplibre-gl').Map }).__carte.isMoving());
  const before = await page.evaluate(() => { const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte; return [m.getCenter().lng, m.getCenter().lat, m.getZoom()]; });
  // « Réessayer » tant que le fond manque : rien ne casse, rien ne se duplique.
  const again = page.waitForRequest(/openfreemap\.org\/planet/);
  await page.locator('[data-hint]').getByRole('button', { name: 'Réessayer' }).click();
  await again;
  await expect(root).toHaveAttribute('data-fond', 'absent');
  await expect(page.locator('[data-hint] button')).toHaveCount(1);
  expect((await page.locator('[data-hint] button').boundingBox())!.height).toBeGreaterThanOrEqual(44); // cible au doigt
  fail = false;
  await page.evaluate(() => dispatchEvent(new Event('online')));
  await expect(root).not.toHaveAttribute('data-fond', 'absent', { timeout: 20_000 });
  await expect(page.locator('[data-hint]')).toBeEmpty();
  await expect(card.locator('.qt')).toBeVisible();
  await expect(page.locator('.maplibregl-canvas')).toHaveCount(1);
  expect(await page.evaluate(() => Boolean((window as unknown as { __carte: import('maplibre-gl').Map }).__carte.getSource('cafes')))).toBe(true);
  await expect(shownCards(page)).toHaveCount(13);
  await expect(card.locator('[data-card]')).toHaveAttribute('aria-current', 'true');
  const after = await page.evaluate(() => { const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte; return [m.getCenter().lng, m.getCenter().lat, m.getZoom()]; });
  after.forEach((v, i) => expect(Math.abs(v - before[i])).toBeLessThan(0.0001));
});

test('une tuile qui échoue une fois ne bascule rien', async ({ page }) => {
  let failed = 0;
  await page.route(/tiles\.openfreemap\.org\/.+\.pbf/, (r) => (/fonts/.test(r.request().url()) || failed++ ? r.continue() : r.abort()));
  await page.goto('/fr/carte/');
  await ready(page);
  await expect.poll(() => failed, { timeout: 20_000 }).toBeGreaterThan(0); // la première tuile est ratée, les suivantes servies
  await page.waitForLoadState('networkidle');
  await expect(page.locator('[data-carte]')).not.toHaveAttribute('data-fond', 'absent');
  await expect(shownCards(page).first().locator('.qt')).toBeVisible();
});

test('tuiles en échec à répétition, description servie : le fond est déclaré absent', async ({ page }) => {
  await page.route(/tiles\.openfreemap\.org\/.+\.pbf/, (r) => (/fonts/.test(r.request().url()) ? r.continue() : r.abort()));
  await page.goto('/fr/carte/');
  await ready(page);
  await expect(page.locator('[data-carte]')).toHaveAttribute('data-fond', 'absent', { timeout: 20_000 });
  await expect(page.locator('[data-hint] button')).toHaveCount(1);
});

test('moteur en échec : rue et numéro, critères gardés après « Réessayer »', async ({ page }) => {
  let fail = true;
  await page.route(/maplibre/, (r) => (fail ? r.abort() : r.continue()));
  await page.goto('/fr/carte/?tag=matcha');
  const retry = page.getByRole('button', { name: 'Réessayer' });
  await expect(retry).toBeVisible({ timeout: 20_000 });
  expect((await retry.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  const card = shownCards(page).first();
  await expect(card.locator('.ad')).toBeVisible();
  await expect(card.getByRole('button', { name: 'Y aller' })).toBeVisible();
  await pick(page, 'brunch');
  const n = await shownCards(page).count();

  fail = false;
  await retry.click();
  await ready(page);
  await expect(page.locator('.maplibregl-canvas')).toHaveCount(1);
  await expect(page.locator('[data-map] [data-status]')).toHaveCount(0);
  await expect(shownCards(page)).toHaveCount(n);
  expect(page.url()).toContain('tag=brunch');
  await expect(card.locator('.qt')).toBeVisible();
});
