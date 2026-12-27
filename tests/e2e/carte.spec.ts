import { test, expect, type Page } from '@playwright/test';
import { pick } from '../helpers/filters';

test.use({ viewport: { width: 375, height: 812 } });

const ready = async (page: Page) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  await page.waitForTimeout(800); // tuiles et regroupements rendus
};
const center = (page: Page) => page.evaluate(() => (window as unknown as { __carte: { getCenter(): { lng: number; lat: number } } }).__carte.getCenter());
// Point écran d'une entité rendue (marqueur ou pastille), cherchée dans la carte.
const screenPoint = (page: Page, layer: 'points' | 'clusters') => page.evaluate((l) => {
  const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte;
  const [f] = m.queryRenderedFeatures(undefined, { layers: [l] }).filter((x) => {
    const p = m.project((x.geometry as { coordinates: [number, number] }).coordinates);
    return p.y > 120 && p.y < 520 && p.x > 30 && p.x < 345; // hors pastilles du haut et hors ruban
  });
  if (!f) return null;
  const p = m.project((f.geometry as { coordinates: [number, number] }).coordinates);
  const box = m.getContainer().getBoundingClientRect();
  return { x: box.left + p.x, y: box.top + p.y, id: f.properties.id as string | undefined };
}, layer);

test('toucher un marqueur fait défiler le ruban jusqu’à sa carte', async ({ page }) => {
  await ready(page);
  // Zoom fort sur un café : plus de regroupement, les marqueurs sont seuls. (Le centre du cadrage initial, lui, peut tomber entre deux cafés.)
  await page.evaluate(() => { const li = document.querySelector<HTMLElement>('[data-ribbon] > li')!; (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo({ center: [Number(li.dataset.lon), Number(li.dataset.lat)], zoom: 16.5 }); });
  await page.waitForTimeout(600);
  const pt = await screenPoint(page, 'points');
  expect(pt).not.toBeNull();
  await page.touchscreen.tap(pt!.x, pt!.y);
  const card = page.locator(`[data-ribbon] li[data-id="${pt!.id}"]`);
  await expect(card.locator('[data-card]')).toHaveAttribute('aria-current', 'true');
  await expect(card).toBeInViewport({ ratio: 0.9 });
});

test('toucher une pastille de regroupement zoome', async ({ page }) => {
  await ready(page);
  const pt = await screenPoint(page, 'clusters');
  expect(pt).not.toBeNull();
  const z0 = await page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.getZoom());
  await page.touchscreen.tap(pt!.x, pt!.y);
  await expect.poll(() => page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.getZoom())).toBeGreaterThan(z0 + 0.5);
});

test('glisser le ruban déplace le centre de la carte', async ({ page }) => {
  await ready(page);
  const before = await center(page);
  await page.locator('[data-ribbon]').evaluate((el) => el.scrollBy({ left: el.clientWidth * 2 }));
  await expect(page.locator('[data-ribbon] [data-card][aria-current="true"]')).toHaveCount(1);
  await expect.poll(async () => {
    const after = await center(page);
    return Math.abs(after.lng - before.lng) + Math.abs(after.lat - before.lat);
  }).toBeGreaterThan(0.0005);
});

test('la page ne défile pas : la molette reste sur la carte', async ({ page }) => {
  await ready(page);
  await page.mouse.move(187, 300);
  await page.mouse.wheel(0, 600);
  await page.waitForTimeout(300);
  expect(await page.evaluate(() => scrollY)).toBe(0);
});

test('un filtre retire les cafés du ruban et garde l’URL partageable', async ({ page }) => {
  await ready(page);
  const all = await page.locator('[data-ribbon] > li:not([hidden])').count();
  await pick(page, 'matcha');
  const n = await page.locator('[data-ribbon] > li:not([hidden])').count();
  expect(n).toBeGreaterThan(0);
  expect(n).toBeLessThan(all);
  expect(page.url()).toContain('tag=matcha');
});

test('/fr/explore/?vue=carte renvoie 301 vers /fr/carte/ avec les filtres', async ({ request }) => {
  const r = await request.get('/fr/explore/?vue=carte&tag=matcha', { maxRedirects: 0 });
  expect(r.status()).toBe(301);
  expect(r.headers().location).toMatch(/\/fr\/carte\/\?tag=matcha$/);
});

test('ruban : un filtre replie sur place la fiche sortie et fait glisser la suivante, sans laisser de style en ligne', async ({ page }) => {
  await ready(page);
  const moving = await page.evaluate(() => {
    const lis = [...document.querySelectorAll<HTMLElement>('[data-ribbon] > li')];
    const out = lis.find((x) => !x.dataset.tags!.split(' ').includes('matcha'))!, stay = lis.find((x, i) => x.dataset.tags!.split(' ').includes('matcha') && i > lis.indexOf(out))!;
    document.querySelector<HTMLElement>('[data-filter="matcha"]')!.click();
    return { hidden: out.hidden, shown: out.offsetWidth > 0, folding: out.getAnimations().length, gliding: stay.getAnimations().length };
  });
  expect(moving).toEqual({ hidden: true, shown: true, folding: 1, gliding: 1 });
  await expect.poll(() => page.locator('[data-ribbon][style]:not([style=""]), [data-ribbon] > li[style]:not([style=""])').count()).toBe(0);
});

test('la carte reste utilisable si MapLibre échoue : le ruban garde les cafés', async ({ page }) => {
  await page.route(/maplibre/, (r) => r.abort());
  await page.goto('/fr/carte/');
  await expect(page.getByText('Carte indisponible pour le moment.', { exact: false })).toBeVisible({ timeout: 20_000 });
  await expect(page.locator('[data-ribbon] > li:not([hidden])')).toHaveCount(37);
});

test('page ville : carte illustrée, « Voir la carte » mène à /fr/carte/, sans MapLibre', async ({ page }) => {
  const libs: string[] = [];
  page.on('request', (r) => { if (/maplibre/i.test(r.url())) libs.push(r.url()); });
  await page.goto('/fr/belgique/liege/');
  await expect(page.getByRole('img', { name: /Carte illustrée de Liège/ })).toHaveAttribute('src', '/brand/maps/liege-landscape.svg');
  await expect(page.getByRole('img', { name: /non à l’échelle/ })).toBeVisible();
  const toMap = page.getByRole('link', { name: 'Voir la carte' });
  await expect(toMap).toHaveAttribute('href', '/fr/carte/');
  expect(libs).toEqual([]);
  await toMap.click();
  await expect(page).toHaveURL(/\/fr\/carte\/$/);
});

test('retour depuis une fiche : même zoom, même centre, même café choisi', async ({ page }) => {
  await ready(page);
  await page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo({ zoom: 16.2, center: [5.5735, 50.6427] }));
  await page.locator('[data-ribbon]').evaluate((el) => el.scrollBy({ left: el.clientWidth }));
  const sel = page.locator('[data-ribbon] li:has([data-card][aria-current="true"])');
  await expect(sel).toHaveCount(1);
  const id = await sel.getAttribute('data-id');
  await page.waitForTimeout(1200); // fin du vol vers le café
  const before = await page.evaluate(() => { const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte; return { z: m.getZoom(), c: m.getCenter() }; });
  await sel.locator('.nm a').click();
  await page.waitForURL(/\/fr\/belgique\/liege\/[^/]+\/$/);
  await page.goBack();
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  const after = await page.evaluate(() => { const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte; return { z: m.getZoom(), c: m.getCenter() }; });
  expect(Math.abs(after.z - before.z)).toBeLessThan(0.05);
  expect(Math.abs(after.c.lng - before.c.lng) + Math.abs(after.c.lat - before.c.lat)).toBeLessThan(0.0005);
  await expect(page.locator(`[data-ribbon] li[data-id="${id}"] [data-card]`)).toHaveAttribute('aria-current', 'true');
  expect(page.url()).not.toMatch(/50\.6|5\.5/); // jamais de coordonnées dans l'URL
});

test('desktop : panneau liste à gauche (380–420 px), carte à droite', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 860 });
  await ready(page);
  const panel = await page.locator('.panel').boundingBox();
  const map = await page.locator('[data-map]').boundingBox();
  expect(panel!.width).toBeGreaterThanOrEqual(380);
  expect(panel!.width).toBeLessThanOrEqual(421);
  expect(map!.x).toBeGreaterThanOrEqual(panel!.x + panel!.width - 1);
  await page.getByRole('combobox', { name: 'Chercher un café, une rue ou un quartier' }).fill('matcha');
  await expect.poll(() => page.locator('[data-ribbon] > li:not([hidden])').count()).toBeLessThan(37);
});

test('fiche flottante : pas de pastille d’état pour un invité, « Y aller » sur une ligne, seules les commandes s’arrondissent, filets de 1 px, crédits en cible de 44 px', async ({ page }) => {
  for (const width of [320, 390]) {
    await page.setViewportSize({ width, height: 700 });
    await ready(page);
    await expect(page.locator('.cc .st')).toHaveCount(0);
    const card = page.locator('[data-ribbon] > li:not([hidden]) .cc').first();
    expect((await card.locator('.act-sm').boundingBox())!.height).toBe(44); // une seule ligne (« Fermer », dans sa feuille, est aussi une .act)
    for (const sel of ['.cc', '.cc .ph', '.maplibregl-ctrl-attrib-button']) await expect(page.locator(sel).first()).toHaveCSS('border-radius', '0px');
    for (const sel of ['.cc .act', '.near']) await expect(page.locator(sel).first()).toHaveCSS('border-radius', '999px'); // kit d'interface : pilule et rond
    for (const sel of ['.cc', '.near']) await expect(page.locator(sel).first()).toHaveCSS('border-top-width', '1px');
    await expect(card.locator('.act-sm')).toHaveCSS('border-top-width', '2px');
    const credits = (await page.locator('.maplibregl-ctrl-attrib-button').boundingBox())!;
    expect(Math.min(credits.width, credits.height)).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(width);
  }
});

test('un café passé sous la fiche compte comme hors de la vue : « Voir tous les résultats » les remet tous entre les boutons et la fiche', async ({ page }) => {
  await ready(page);
  const fit = page.getByRole('button', { name: 'Voir tous les résultats' });
  // Position écran de chaque café, et bornes de la zone libre (sous la rangée des boutons, au-dessus du ruban).
  const covered = () => page.evaluate(() => {
    const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte;
    const map = m.getContainer().getBoundingClientRect(), bottom = document.querySelector('[data-ribbon]')!.getBoundingClientRect().top - map.top, top = document.querySelector('.near')!.getBoundingClientRect().bottom - map.top;
    const ys = [...document.querySelectorAll<HTMLElement>('[data-ribbon] > li:not([hidden])')].map((li) => m.project([Number(li.dataset.lon), Number(li.dataset.lat)]).y);
    return { n: ys.filter((y) => y < top || y > bottom).length, lowest: Math.max(...ys), bottom };
  });
  if (await fit.isVisible()) await fit.click();
  await expect(fit).toBeHidden();
  const all = await covered();
  expect(all.n).toBe(0);
  // La carte glisse vers le bas : le café le plus au sud passe sous la fiche, tous restent sur l'écran.
  await page.evaluate((d) => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.panBy([0, -d], { duration: 0 }), all.bottom - all.lowest + 30);
  await expect(fit).toBeVisible();
  expect((await covered()).n).toBeGreaterThan(0);
  await fit.click();
  await expect(fit).toBeHidden();
  expect((await covered()).n).toBe(0);
});

test.describe('ma position', () => {
  const ME = { latitude: 50.6475, longitude: 5.5605 }; // Sainte-Marguerite, à quelques rues du café le plus proche
  test.use({ geolocation: ME, permissions: ['geolocation'] });
  test('localisation déjà permise : « Toi » est sur la carte dès l’ouverture, sans la bouger ; « Autour de moi » cadre toi et le café', async ({ page }) => {
    await ready(page);
    const me = page.getByRole('img', { name: 'Ta position' });
    await expect(me).toHaveCount(1);
    await page.getByRole('button', { name: 'Autour de moi' }).click();
    await expect(page.locator('[data-hint]')).toContainText('Le plus proche');
    await page.waitForTimeout(1800); // fin du cadrage et du défilement du ruban
    const zone = await page.evaluate(() => ({ top: document.querySelector('.near')!.getBoundingClientRect().bottom, bottom: document.querySelector('[data-ribbon]')!.getBoundingClientRect().top }));
    const dot = (await me.boundingBox())!;
    const cafe = await page.evaluate(() => {
      const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte, li = document.querySelector<HTMLElement>('[data-ribbon] li:has([aria-current="true"])')!;
      return { x: m.project([Number(li.dataset.lon), Number(li.dataset.lat)]).x, y: m.project([Number(li.dataset.lon), Number(li.dataset.lat)]).y + m.getContainer().getBoundingClientRect().top };
    });
    for (const p of [{ x: dot.x, y: dot.y }, cafe]) {
      expect(p.x).toBeGreaterThan(0); expect(p.x).toBeLessThan(375);
      expect(p.y).toBeGreaterThan(zone.top); expect(p.y).toBeLessThan(zone.bottom);
    }
    expect(page.url()).not.toMatch(/50\.6|5\.5/);
  });
  test('ruban qui avance par à-coups (appareil lent) : « Toi » reste cadré, puis un glissement du doigt choisit de nouveau un café', async ({ page }) => {
    await page.addInitScript(() => {
      Element.prototype.scrollIntoView = function (this: HTMLElement) {
        const r = this.closest<HTMLElement>('[data-ribbon]')!, from = r.scrollLeft, to = this.offsetLeft - (r.clientWidth - this.offsetWidth) / 2, t0 = performance.now();
        r.style.scrollSnapType = 'none';
        const step = () => { const k = Math.min(1, (performance.now() - t0) / 2400); r.scrollLeft = from + (to - from) * k; if (k < 1) setTimeout(step, 200); };
        step();
      };
    });
    await ready(page);
    await page.getByRole('button', { name: 'Autour de moi' }).click();
    await expect(page.locator('[data-hint]')).toContainText('Le plus proche');
    const picked = page.locator('[data-ribbon] li:has([aria-current="true"])');
    const near = await picked.getAttribute('data-id');
    await page.waitForTimeout(3800);
    expect(await picked.getAttribute('data-id')).toBe(near);
    expect((await page.getByRole('img', { name: 'Ta position' }).boundingBox())!.x).toBeGreaterThan(0);
    await page.locator('[data-ribbon]').evaluate((r) => { r.dispatchEvent(new PointerEvent('pointerdown')); r.scrollLeft += r.scrollLeft > 600 ? -600 : 600; });
    await expect.poll(() => picked.getAttribute('data-id')).not.toBe(near);
  });
});

test('sans permission, la carte ne demande pas la position à l’ouverture', async ({ page }) => {
  await page.addInitScript(() => { (window as any).__geo = 0; navigator.geolocation.getCurrentPosition = () => { (window as any).__geo++; }; });
  await ready(page);
  expect(await page.evaluate(() => (window as any).__geo)).toBe(0);
  await expect(page.getByRole('img', { name: 'Ta position' })).toHaveCount(0);
});
