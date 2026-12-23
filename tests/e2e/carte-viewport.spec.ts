import { test, expect, type Page } from '@playwright/test';

// Kit V7 §3 : filtrer ne déplace jamais la carte. WebGL tourne dans Chromium headless tel quel (pas besoin de swiftshader).
type V = { lng: number; lat: number; z: number };
const view = (page: Page) => page.evaluate(() => {
  const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte;
  const c = m.getCenter();
  return { lng: c.lng, lat: c.lat, z: m.getZoom() };
});
const same = (a: V, b: V) => {
  expect(Math.abs(a.z - b.z)).toBeLessThan(0.01);
  expect(Math.abs(a.lng - b.lng) + Math.abs(a.lat - b.lat)).toBeLessThan(0.0001);
};
const ready = async (page: Page, url = '/fr/carte/') => {
  await page.goto(url);
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
};
const B = { center: [5.6, 50.62] as [number, number], zoom: 14 };
const chip = (page: Page, name: string) => page.locator('[data-filters]').getByRole('button', { name, exact: true });

test('filtres, remise à zéro et recherche vide ne recadrent pas la carte', async ({ page }) => {
  await ready(page);
  await page.evaluate((b) => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo(b), B);
  const b = await view(page);
  expect(Math.abs(b.lng - B.center[0])).toBeLessThan(0.0001);

  await chip(page, 'Matcha').click();
  await expect(page).toHaveURL(/tag=matcha/);
  await expect(page.locator('[data-ribbon] > li:not([hidden])')).toHaveCount(14);
  same(await view(page), b);

  await chip(page, 'Brunch').click();
  same(await view(page), b);

  await page.locator('[data-filters] [data-clear]').click();
  await expect(page.locator('[data-ribbon] > li:not([hidden])')).toHaveCount(38);
  same(await view(page), b);

  // Recherche sans résultat : aucun recadrage implicite.
  await page.locator('[data-filters] input[name="q"]').evaluate((el: HTMLInputElement) => { el.value = 'zzzzz-introuvable'; el.form!.requestSubmit(); });
  await expect(page.locator('[data-empty]')).toBeVisible();
  same(await view(page), b);
});

test('« Voir tous les résultats » est la seule action qui recadre sur le filtre', async ({ page }) => {
  await ready(page);
  await page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo({ center: [5.3, 50.9], zoom: 15 }));
  await chip(page, 'Matcha').click();
  const fit = page.getByRole('button', { name: 'Voir tous les résultats' });
  await expect(fit).toBeVisible();
  const before = await view(page);
  await fit.click();
  await expect.poll(async () => Math.abs((await view(page)).lng - before.lng)).toBeGreaterThan(0.01);
  await expect(fit).toBeHidden();
});

// Rectangle de chaque marqueur ou groupe rendu (centre ± rayon, trait compris) contre ceux de l'interface posée sur la carte.
const underUi = async (page: Page) => {
  await page.evaluate(() => new Promise<void>((res) => { const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte; const ok = () => (m.loaded() && !m.isMoving() ? res() : m.once('idle', ok)); ok(); }));
  return page.evaluate(() => {
    const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte, o = document.querySelector('[data-map]')!.getBoundingClientRect();
    const ui = [...document.querySelectorAll('.carte .filters .bar, .carte .filters .chips-wrap, [data-near], [data-fit], [data-ribbon] > li:not([hidden]), .tabbar')]
      .map((el) => [el.className || el.tagName, el.getBoundingClientRect()] as const).filter(([, r]) => r.width > 0);
    const marks = m.queryRenderedFeatures({ layers: ['clusters', 'points'] }).map((f) => {
      const p = m.project((f.geometry as { coordinates: [number, number] }).coordinates), n = f.properties.point_count ?? 1;
      return { id: f.properties.slug ?? `groupe de ${n}`, x: o.left + p.x, y: o.top + p.y, r: f.properties.cluster ? (n >= 15 ? 25 : n >= 5 ? 21 : 17) + 3 : 13.5 };
    });
    return { marks: marks.length, under: marks.flatMap((k) => ui.filter(([, r]) => k.x + k.r > r.left && k.x - k.r < r.right && k.y + k.r > r.top && k.y - k.r < r.bottom).map(([n]) => `${k.id} sous ${n}`)) };
  });
};
for (const size of [{ width: 320, height: 568 }, { width: 390, height: 844 }]) {
  test(`${size.width} px : aucun marqueur ni groupe sous l’interface au chargement, ni après « Voir tous les résultats »`, async ({ page }) => {
    await page.setViewportSize(size);
    await ready(page);
    const first = await underUi(page);
    expect(first.marks).toBeGreaterThan(0);
    expect(first.under).toEqual([]);
    await page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo({ center: [5.3, 50.9], zoom: 15 }));
    await page.getByRole('button', { name: 'Voir tous les résultats' }).click();
    const all = await underUi(page);
    expect(all.marks).toBeGreaterThan(0);
    expect(all.under).toEqual([]);
  });
}

test('retour arrière avec ?tag= : même cadrage B et même filtre', async ({ page }) => {
  await ready(page);
  await page.evaluate((b) => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo(b), B);
  await chip(page, 'Matcha').click();
  await page.waitForTimeout(200);
  const b = await view(page);
  await page.goto('/fr/');
  await page.goBack();
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  expect(page.url()).toContain('tag=matcha');
  await expect(chip(page, 'Matcha')).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('[data-ribbon] > li:not([hidden])')).toHaveCount(14);
  same(await view(page), b);
});

test('changement de langue : le cadrage suit (sessionStorage)', async ({ page }) => {
  await ready(page);
  await page.evaluate((b) => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo(b), B);
  await page.waitForTimeout(200);
  const b = await view(page);
  const other = await page.evaluate(() => document.querySelector<HTMLAnchorElement>('link[rel="alternate"][hreflang]:not([hreflang="fr"]):not([hreflang="x-default"])')?.getAttribute('href'));
  test.skip(!other, 'aucune autre langue publiée');
  await ready(page, new URL(other!).pathname);
  same(await view(page), b);
});

test('MapLibre en échec : bouton Réessayer, la liste reste utilisable', async ({ page }) => {
  let fail = true;
  await page.route(/maplibre/, (r) => (fail ? r.abort() : r.continue()));
  await page.goto('/fr/carte/');
  const retry = page.getByRole('button', { name: 'Réessayer' });
  await expect(retry).toBeVisible({ timeout: 20_000 });
  await chip(page, 'Matcha').click();
  await expect(page.locator('[data-ribbon] > li:not([hidden])')).toHaveCount(14);
  fail = false;
  await retry.click();
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
});
