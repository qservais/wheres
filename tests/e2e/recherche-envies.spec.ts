import { test, expect, type Page } from '@playwright/test';

// Issue 139 : taper une envie (« matcha », « brunch ») donne les mêmes adresses que sa pastille, sur l'accueil, Explorer, la carte et la page ville.
// On compare des ensembles d'identifiants à données égales, jamais un nombre de cafés figé.
const rows = (page: Page) => page.locator('[data-results] > li:not([hidden])').evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.slug!).sort());
const ribbon = (page: Page) => page.locator('[data-ribbon] > li:not([hidden])').evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.id!).sort());
const pressed = (page: Page, tag: string) => expect(page.locator(`.opt[data-filter="${tag}"]`)).toHaveAttribute('aria-pressed', 'true');
/** Ce que donne la pastille : la référence. */
async function parPastille(page: Page, path: string, tag: string, read = rows) {
  await page.goto(`${path}?tag=${tag}`);
  const want = await read(page);
  expect(want.length).toBeGreaterThan(1); // plusieurs adresses, sinon le test ne prouve rien
  return want;
}

for (const envie of ['matcha', 'brunch']) for (const width of [320, 390, 1280]) {
  test(`Explorer ${width} px : « ${envie} » tapé donne la liste de la pastille`, async ({ page }) => {
    await page.setViewportSize({ width, height: 800 });
    const want = await parPastille(page, '/fr/explore/', envie);
    const count = await page.locator('[data-count]').textContent();

    // Lien direct : le mot devient le filtre.
    await page.goto(`/fr/explore/?q=${envie}`);
    await expect(page).toHaveURL(new RegExp(`/fr/explore/\\?tag=${envie}$`));
    expect(await rows(page)).toEqual(want);

    // Saisie : casse et espaces ignorés, la liste suit pendant la frappe.
    await page.goto('/fr/explore/');
    const all = await rows(page);
    const q = page.locator('#ex-q');
    await q.fill(`  ${envie.toUpperCase()} `);
    await expect.poll(() => rows(page)).toEqual(want);
    // Entrée : la pastille se coche, le champ se vide, aucun mot ne reste dans l'adresse.
    await q.press('Enter');
    await expect(q).toHaveValue('');
    await pressed(page, envie);
    await expect(page).toHaveURL(new RegExp(`/fr/explore/\\?tag=${envie}$`));
    expect(await rows(page)).toEqual(want);
    await expect(page.locator('[data-count]')).toHaveText(count!);
    await expect(page.locator('[data-empty]')).toBeHidden();

    // Retrait du filtre : toute la liste revient, sans mot résiduel.
    await page.locator('[data-clear]').click();
    await expect.poll(() => rows(page)).toEqual(all);
    await expect(q).toHaveValue('');
    await expect(page).toHaveURL(/\/fr\/explore\/$/);
  });
}

test('Explorer : la suggestion « Filtre » se choisit au clavier ou au doigt', async ({ page }) => {
  const want = await parPastille(page, '/fr/explore/', 'matcha');
  for (const choose of ['clavier', 'doigt']) {
    await page.goto('/fr/explore/');
    const q = page.locator('#ex-q');
    await q.fill('matc');
    const o = page.locator('#ex-q-list [role="option"]').first();
    await expect(o).toContainText('Matcha');
    await expect(o).toContainText(/Filtre · \d+ cafés/);
    if (choose === 'clavier') { await page.keyboard.press('ArrowDown'); await page.keyboard.press('Enter'); } else await o.click();
    await expect(q).toHaveValue('');
    await pressed(page, 'matcha');
    expect(await rows(page)).toEqual(want);
  }
});

test('Explorer : cumul avec un quartier, retour depuis une fiche, noms proches gardés', async ({ page }) => {
  const want = await parPastille(page, '/fr/explore/', 'brunch');
  await page.goto('/fr/explore/');
  const q = page.locator('#ex-q');
  await q.fill('brunch');
  await q.press('Enter');
  await pressed(page, 'brunch');
  // Un quartier en plus : le filtre reste, le texte s'ajoute.
  const quartier = await page.locator('[data-results] > li:not([hidden])').first().evaluate((li) => { const d = (li as HTMLElement).dataset; return (d.addrs ? JSON.parse(d.addrs)[0].text : d.text) as string; });
  const mot = quartier.split(' ').at(-1)!;
  await q.fill(mot);
  await expect(page).toHaveURL(/q=.+&tag=brunch$/);
  const both = await rows(page);
  expect(both.length).toBeGreaterThan(0);
  expect(both.every((s) => want.includes(s))).toBe(true);
  // Aller sur une fiche et revenir : le filtre et la liste sont retrouvés.
  await q.fill('');
  await expect.poll(() => rows(page)).toEqual(want);
  await page.locator('[data-results] > li:not([hidden]) a').first().click();
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\/[^/]+\/$/);
  await page.goBack();
  await expect(page).toHaveURL(/\/fr\/explore\/\?tag=brunch$/);
  await pressed(page, 'brunch');
  expect(await rows(page)).toEqual(want);

  // Un nom seulement proche d'une envie reste une recherche de texte, comme une rue ou un café.
  await page.goto('/fr/explore/');
  await q.fill('brunch de');
  await q.press('Enter');
  await expect(q).toHaveValue('brunch de');
  await expect(page).toHaveURL(/\?q=brunch\+de$/);
  await expect(page.locator('.opt[data-filter="brunch"]')).toHaveAttribute('aria-pressed', 'false');
  for (const texte of ['brunch de', 'rue', 'cafe']) {
    const res = await page.request.get(`/fr/explore/?q=${encodeURIComponent(texte)}`, { maxRedirects: 0 });
    expect(res.status(), texte).toBe(200);
  }
});

test('lien direct sans JavaScript : Explorer, carte et page ville renvoient vers le filtre, le reste est gardé', async ({ page }) => {
  const to = async (url: string) => { const r = await page.request.get(url, { maxRedirects: 0 }); expect(r.status(), url).toBe(302); return r.headers().location; };
  expect(await to('/fr/explore/?q=Matcha')).toBe('/fr/explore/?tag=matcha');
  expect(await to('/fr/explore/?q=%20BRUNCH%20&tag=maintenant&tri=likes')).toBe('/fr/explore/?tag=maintenant&tri=likes&tag=brunch');
  expect(await to('/fr/carte/?q=brunch')).toBe('/fr/carte/?tag=brunch');
  expect(await to('/fr/belgique/liege/?q=matcha')).toBe('/fr/belgique/liege/?tag=matcha#toutes');
});

test('accueil : avec et sans JavaScript, chercher « brunch » ouvre Explorer sur le filtre', async ({ page, browser }) => {
  const want = await parPastille(page, '/fr/explore/', 'brunch');
  // La loupe ouvre le champ sur place, curseur dedans.
  const loupe = async () => { await page.goto('/fr/'); await page.locator('a[data-chercher]:visible').click(); await expect(page.locator('#q')).toBeFocused(); };
  await loupe();
  await page.locator('#q').fill('Brunch');
  await page.locator('#q').press('Enter');
  await expect(page).toHaveURL(/\/fr\/explore\/\?tag=brunch$/);
  await pressed(page, 'brunch');
  await expect(page.locator('#ex-q')).toHaveValue('');
  expect(await rows(page)).toEqual(want);

  // La suggestion de l'accueil mène au même endroit.
  await loupe();
  await page.locator('#q').fill('brun');
  await page.locator('#q-list [role="option"]').filter({ hasText: 'Filtre ·' }).click();
  await expect(page).toHaveURL(/\/fr\/explore\/\?tag=brunch$/);
  expect(await rows(page)).toEqual(want);

  const ctx = await browser.newContext({ javaScriptEnabled: false });
  const nojs = await ctx.newPage();
  await nojs.goto('/fr/');
  await nojs.locator('a[data-chercher]:visible').click(); // sans JavaScript, la loupe mène au champ d'Explorer
  await expect(nojs).toHaveURL(/\/fr\/explore\/#chercher$/);
  await nojs.locator('#ex-q').fill('brunch');
  await nojs.locator('#ex-q').press('Enter');
  await expect(nojs).toHaveURL(/\/fr\/explore\/\?(tri=&)?tag=brunch$/);
  expect(await rows(nojs)).toEqual(want);
  await ctx.close();
});

test('carte : « matcha » tapé donne les cafés de la pastille, sans recadrer', async ({ page }) => {
  const want = await parPastille(page, '/fr/carte/', 'matcha', ribbon);
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  const view = () => page.evaluate(() => { const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte; const c = m.getCenter(); return { lng: c.lng, lat: c.lat, z: m.getZoom() }; });
  await page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo({ center: [5.6, 50.62], zoom: 14 }));
  const a = await view();
  const q = page.locator('#carte-q');
  await q.fill('Matcha');
  await q.press('Enter');
  await expect(q).toHaveValue('');
  await pressed(page, 'matcha');
  await expect(page).toHaveURL(/\/fr\/carte\/\?tag=matcha$/);
  await expect.poll(() => ribbon(page)).toEqual(want);
  const b = await view();
  expect(Math.abs(a.z - b.z)).toBeLessThan(0.01);
  expect(Math.abs(a.lng - b.lng) + Math.abs(a.lat - b.lat)).toBeLessThan(0.0001);
});

test('page ville : « brunch » tapé dans « Toutes les adresses » coche le filtre', async ({ page }) => {
  const want = await parPastille(page, '/fr/belgique/liege/', 'brunch');
  await page.goto('/fr/belgique/liege/');
  const q = page.locator('#ville-q');
  await q.fill('brunch');
  await q.press('Enter');
  await expect(q).toHaveValue('');
  await pressed(page, 'brunch');
  expect(await rows(page)).toEqual(want);
});

test('mot tapé sans Entrée : la pastille se coche dès qu’on ouvre les filtres, et s’enlève', async ({ page }) => {
  const want = await parPastille(page, '/fr/explore/', 'matcha');
  await page.goto('/fr/explore/');
  const all = await rows(page);
  await page.locator('#ex-q').fill('matcha');
  await expect.poll(() => rows(page)).toEqual(want);
  await page.keyboard.press('Escape'); // la liste de suggestions recouvre « Filtres » sur téléphone
  await page.locator('[data-pick-open]').click();
  const chip = page.locator('.opt[data-filter="matcha"]');
  await chip.click(); // elle paraissait décochée : ce geste la coche, le mot quitte le champ
  await expect(chip).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('#ex-q')).toHaveValue('');
  expect(await rows(page)).toEqual(want);
  await chip.click();
  await expect(chip).toHaveAttribute('aria-pressed', 'false');
  await expect.poll(() => rows(page)).toEqual(all);
});

test('ordinateur : la loupe garde les filtres d’Explorer, ne passe jamais pour la page courante, et le retour rend la place dans la liste', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 860 });
  await page.goto('/fr/');
  await page.locator('.main-nav').getByRole('link', { name: 'Explorer' }).click();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  const loupe = page.locator('.site-header a[data-chercher]');
  await expect(loupe).not.toHaveAttribute('aria-current', /./);
  const champ = page.locator('[data-explore] input[name="q"]');
  await champ.fill('cafe');
  await expect(page).toHaveURL(/q=cafe/);
  await champ.blur();
  await loupe.click();
  await expect(champ).toBeFocused();
  await expect(page).toHaveURL(/q=cafe/);
  // Depuis une autre page : le champ est prêt, puis la fiche et son retour ne font pas remonter la liste.
  await page.goto('/fr/methode/');
  await loupe.click();
  await expect(champ).toBeFocused();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await champ.blur();
  const fiche = page.locator('[data-results] > li:not([hidden]) a[href*="/belgique/liege/"]').nth(12);
  await fiche.scrollIntoViewIfNeeded();
  await page.waitForTimeout(300);
  const y = await page.evaluate(() => scrollY);
  await fiche.click();
  await expect(page).toHaveURL(/\/belgique\/liege\/.+/);
  await page.goBack();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await page.waitForTimeout(500);
  expect(Math.abs((await page.evaluate(() => scrollY)) - y)).toBeLessThan(4);
});
