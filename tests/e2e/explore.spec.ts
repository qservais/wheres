import { test, expect } from '@playwright/test';
import { pick } from '../helpers/filters';

const visible = (page: import('@playwright/test').Page) => page.locator('[data-results] > li:not([hidden])');
// Adresses d'une ligne : enseigne (data-addrs) ou café seul. Chaque adresse est évaluée à part.
const addrsOf = (els: Element[]) => els.map((e) => { const d = (e as HTMLElement).dataset; return d.addrs ? JSON.parse(d.addrs) as { tags: string[]; text: string }[] : [{ tags: (d.tags ?? '').split(' '), text: d.text ?? '' }]; });

test('un filtre met à jour la liste et le lien vers la carte', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-cafe-map]')).toHaveCount(0); // liste seule : la carte vit sur /fr/carte/
  await expect(visible(page)).toHaveCount(34);
  await pick(page, 'matcha');
  await expect(page.locator('[data-filter="matcha"]')).toHaveAttribute('aria-pressed', 'true');
  const n = await visible(page).count();
  expect(n).toBeGreaterThan(0);
  expect(n).toBeLessThan(34);
  for (const a of await visible(page).evaluateAll(addrsOf)) expect(a.some((x) => x.tags.includes('matcha'))).toBe(true);
  await expect(page.locator('[data-to-map]')).toHaveAttribute('href', '/fr/carte/?tag=matcha');
  await expect(page.locator('[data-count]')).toHaveText(/^\d+ cafés?$/);
  expect(page.url()).toContain('tag=matcha');
});

test('la liste filtre sans carte', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(visible(page)).toHaveCount(34);
  await pick(page, 'brunch');
  expect(await visible(page).count()).toBeLessThan(34);
});

test('les URL à facettes portent noindex, pas la page nue', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('meta[name="robots"]')).toHaveCount(0);
  await page.goto('/fr/explore/?tag=matcha');
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', 'noindex, follow'); // les liens vers les fiches restent suivis
  // Carte filtrée : même règle. Page privée : nofollow.
  expect(await (await page.request.get('/fr/carte/?tag=matcha')).text()).toContain('<meta name="robots" content="noindex, follow">');
  expect(await (await page.request.get('/fr/connexion/')).text()).toContain('<meta name="robots" content="noindex, nofollow">');
  // Sans JS aussi, le filtre serveur s'applique.
  expect(await visible(page).count()).toBeLessThan(34);
});

test('API : /api/cafes.json filtre et trie par distance', async ({ request }) => {
  const r = await request.get('/api/cafes.json?city=liege&tags=matcha&near=50.6455,5.5734');
  expect(r.headers()['cache-control']).toContain('no-store');
  const { cafes } = await r.json();
  expect(cafes.length).toBeGreaterThan(0);
  expect(cafes.every((c: { tags: string[] }) => c.tags.includes('matcha'))).toBe(true);
  const d = cafes.map((c: { distance_m: number }) => c.distance_m);
  expect(d).toEqual([...d].sort((a: number, b: number) => a - b));
});

test('recherche nom + adresse, 0 résultat, « Effacer les filtres »', async ({ page }) => {
  await page.goto('/fr/explore/');
  const search = page.getByRole('combobox', { name: 'Chercher un café, une rue ou un quartier' });
  await expect(search).toHaveAttribute('placeholder', 'Café, rue, quartier…');
  await search.fill('hors-chateau');
  await expect.poll(() => visible(page).count()).toBeLessThan(34);
  for (const a of await visible(page).evaluateAll(addrsOf)) expect(a.some((x) => x.text.includes('hors-chateau'))).toBe(true);
  expect(page.url()).toContain('q=hors-chateau');
  await search.fill('zzzz-introuvable');
  await expect(visible(page)).toHaveCount(0);
  await expect(page.locator('[data-count]')).toHaveText('0 café');
  await page.locator('[data-empty]').getByRole('link', { name: 'Effacer les filtres' }).click();
  await expect(visible(page)).toHaveCount(34);
  await expect(search).toHaveValue('');
  expect(page.url()).not.toContain('q=');
});

test('les filtres reviennent avec le retour arrière depuis une fiche', async ({ page }) => {
  await page.goto('/fr/explore/');
  await pick(page, 'brunch');
  const n = await visible(page).count();
  const first = visible(page).first().locator('h3 a');
  await first.click();
  await page.waitForURL(/\/fr\/belgique\/liege\/[^/]+\/$/);
  await page.goBack();
  await expect(page).toHaveURL(/tag=brunch/);
  await expect(page.locator('[data-filter="brunch"]')).toHaveAttribute('aria-pressed', 'true');
  await expect(visible(page)).toHaveCount(n);
});

test('téléphone : un filtre replie les lignes sorties (et déplie la ligne des filtres actifs) au lieu de tout changer d’un coup ; net en mouvement réduit', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(visible(page)).toHaveCount(34);
  // Synchrone, donc insensible à la charge : état d'une ligne sans brunch et de la ligne des filtres actifs juste après le clic.
  const toggle = () => page.evaluate(() => {
    const brunch = (li: HTMLElement) => (li.dataset.addrs ? JSON.parse(li.dataset.addrs).some((a: { tags: string[] }) => a.tags.includes('brunch')) : (li.dataset.tags ?? '').split(' ').includes('brunch'));
    const li = [...document.querySelectorAll<HTMLElement>('[data-results] > li')].find((x) => !brunch(x))!;
    const active = document.querySelector<HTMLElement>('[data-active]')!;
    document.querySelector<HTMLElement>('[data-filter="brunch"]')!.click();
    return { hidden: li.hidden, shown: li.offsetHeight > 0, moving: li.getAnimations().length, activeHidden: active.hidden, activeMoving: active.getAnimations().length };
  });
  expect(await toggle()).toEqual({ hidden: true, shown: true, moving: 1, activeHidden: false, activeMoving: 1 }); // cachée pour les lecteurs d'écran et les compteurs, encore à l'écran le temps de se replier
  const leftovers = () => page.locator('[data-results] > li[style]:not([style=""]), [data-active][style]:not([style=""])').count();
  await expect.poll(leftovers).toBe(0); // repli fini : plus aucun style en ligne
  expect(await page.locator('[data-results] > li[hidden]').evaluateAll((els) => els.every((e) => (e as HTMLElement).offsetHeight === 0))).toBe(true);
  expect(await toggle()).toEqual({ hidden: false, shown: false, moving: 1, activeHidden: true, activeMoving: 1 }); // elle revient en partant de 0
  await expect.poll(leftovers).toBe(0);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  expect(await toggle()).toEqual({ hidden: true, shown: false, moving: 0, activeHidden: false, activeMoving: 0 });
});

test('plusieurs colonnes (768 px) : la carte sortie se replie sur place, celles qui restent glissent vers leur case ; net en mouvement réduit', async ({ page }) => {
  await page.setViewportSize({ width: 768, height: 1024 });
  await page.goto('/fr/explore/');
  await expect(visible(page)).toHaveCount(34);
  // Synchrone : une carte sans brunch, et la première carte avec brunch placée après elle (elle change de case), juste après le clic.
  const toggle = () => page.evaluate(() => {
    const brunch = (li: HTMLElement) => (li.dataset.addrs ? JSON.parse(li.dataset.addrs).some((a: { tags: string[] }) => a.tags.includes('brunch')) : (li.dataset.tags ?? '').split(' ').includes('brunch'));
    const lis = [...document.querySelectorAll<HTMLElement>('[data-results] > li')];
    const out = lis.find((x) => !brunch(x))!, stay = lis.find((x, i) => brunch(x) && i > lis.indexOf(out))!;
    document.querySelector<HTMLElement>('[data-filter="brunch"]')!.click();
    return { hidden: out.hidden, shown: out.offsetHeight > 0, folding: out.getAnimations().length, gliding: stay.getAnimations().length };
  });
  expect(await toggle()).toEqual({ hidden: true, shown: true, folding: 1, gliding: 1 }); // cachée pour les compteurs, encore à l'écran le temps de se replier
  const leftovers = () => page.locator('[data-results][style]:not([style=""]), [data-results] > li[style]:not([style=""])').count();
  await expect.poll(leftovers).toBe(0);
  expect(await toggle()).toEqual({ hidden: false, shown: true, folding: 1, gliding: 1 }); // elle se déplie, les autres retournent à leur case
  await expect.poll(leftovers).toBe(0);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  expect(await toggle()).toEqual({ hidden: true, shown: false, folding: 0, gliding: 0 });
});

test('stockage bloqué (Safari « Bloquer tous les cookies ») : aucune erreur JS, les filtres marchent', async ({ page }) => {
  await page.addInitScript(() => {
    for (const k of ['sessionStorage', 'localStorage']) Object.defineProperty(window, k, { get() { throw new DOMException('The operation is insecure.', 'SecurityError'); } });
  });
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/fr/explore/');
  await expect(visible(page)).toHaveCount(34);
  await pick(page, 'brunch');
  expect(await visible(page).count()).toBeLessThan(34);
  expect(errors).toEqual([]);
});

test('sans JS, un filtre bascule par redirection', async ({ request }) => {
  const r = await request.get('/fr/explore/?tag=brunch&toggle=tag:matcha', { maxRedirects: 0 });
  expect(r.status()).toBe(303);
  expect(r.headers().location).toBe('/fr/explore/?tag=brunch&tag=matcha');
});

test('carte café : cœur hors du lien, titre h3, adresse ; « Autour de moi » ne géolocalise qu’au clic', async ({ page }) => {
  await page.addInitScript(() => {
    (window as any).__geo = 0;
    navigator.geolocation.getCurrentPosition = (_ok: unknown, ko: (e: { code: number }) => void) => { (window as any).__geo++; ko({ code: 1 }); };
  });
  await page.goto('/fr/explore/');
  const card = page.locator('[data-results] > li').first();
  await expect(card.locator('h3 a')).toBeVisible();
  await expect(card.locator('.like-btn')).toBeVisible();
  expect(await card.locator('a .like-btn, a button').count()).toBe(0);
  const box = await card.locator('.like-btn').boundingBox();
  expect(box!.width).toBeGreaterThanOrEqual(44);
  expect(box!.height).toBeGreaterThanOrEqual(44);
  const url = page.url();
  await card.locator('.like-btn').click();
  expect(page.url()).toBe(url);
  expect(await page.evaluate(() => (window as any).__geo)).toBe(0);
  await page.getByRole('button', { name: 'Autour de moi' }).click();
  await expect(page.getByText('Localisation refusée', { exact: false })).toBeVisible();
  await expect(page.locator('[data-near-hint]').getByRole('link', { name: 'Liège' })).toBeVisible();
  expect(page.url()).toBe(url);
});

test('pas de débordement horizontal à 320 px', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 });
  for (const path of ['/fr/explore/', '/fr/', '/fr/belgique/liege/']) {
    await page.goto(path);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), path).toBeLessThanOrEqual(0);
  }
});

test('les photos « lazy » à l’écran se chargent malgré leur masque d’apparition', async ({ page }) => {
  await page.goto('/fr/explore/');
  const photo = page.locator('[data-results] img[loading="lazy"][src^="/media/"]').first();
  await photo.scrollIntoViewIfNeeded();
  await expect(photo).toHaveAttribute('data-ld', /./); // posé au chargement ou à l'échec : l'image a bien été demandée
});

test('sélecteur : plusieurs choix à la suite, chacun annonce ce qu’il laisserait, le bouton compte les filtres', async ({ page }) => {
  await page.goto('/fr/explore/');
  await page.locator('[data-pick-open]').click();
  const opt = (f: string) => page.locator(`[data-filter="${f}"]`);
  const n = async (f: string) => Number(await opt(f).locator('[data-opt-n]').textContent());
  await expect(opt('matcha')).toBeVisible();
  const brunch = await n('brunch'), matcha = await n('matcha');
  await opt('matcha').click();
  await expect(page.locator('[data-pick-ok]')).toHaveText(`Voir ${matcha} cafés`);
  expect(await n('brunch')).toBeLessThan(brunch); // le nombre suit les choix déjà faits
  const both = await n('brunch');
  await opt('brunch').click(); // la feuille est restée ouverte
  await expect(page.locator('[data-count]')).toHaveText(new RegExp(`^${both} cafés?$`));
  await page.locator('[data-pick-ok]').click();
  await expect(opt('matcha')).toBeHidden();
  await expect(page.locator('[data-pick-n]')).toHaveText('2');
  await expect(page.locator('[data-active-n]')).toHaveText('Matcha, Brunch');
  await page.locator('[data-clear]').click();
  await expect(visible(page)).toHaveCount(34);
  await expect(page.locator('[data-pick-n]')).toBeHidden();
});

test('tri : aimés, visités, A à Z ; il reste avec un filtre et après un aller-retour, le serveur rend le même ordre', async ({ page }) => {
  await page.goto('/fr/explore/');
  const order = () => page.locator('[data-results] > li').evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.slug));
  const values = (k: string) => page.locator('[data-results] > li').evaluateAll((els, k) => els.map((e) => Number((e as HTMLElement).dataset[k])), k);
  const az = await order();
  for (const k of ['likes', 'visites']) {
    await page.locator('[data-sort]').selectOption(k);
    await expect(page).toHaveURL(new RegExp(`tri=${k}`));
    const v = await values(k);
    expect(v).toEqual([...v].sort((a, b) => b - a));
  }
  const byVisits = await order();
  await pick(page, 'brunch');
  await expect(page).toHaveURL(/tag=brunch&tri=visites/);
  await expect(page.locator('[data-to-map]')).toHaveAttribute('href', '/fr/carte/?tag=brunch');
  await page.goto('/fr/explore/?tri=visites');
  expect(await order()).toEqual(byVisits);
  await page.locator('[data-sort]').selectOption('');
  expect(await order()).toEqual(az);
  expect(page.url()).not.toContain('tri=');
});

test('quartiers : une rangée pour une ville, vers leur page ou vers la liste filtrée ; absente d’une recherche', async ({ page }) => {
  await page.goto('/fr/explore/');
  const row = page.getByRole('region', { name: 'Quartiers de Liège' }), links = row.locator('li a');
  expect(await links.count()).toBeLessThanOrEqual(8);
  for (const href of await links.evaluateAll((l) => l.map((a) => a.getAttribute('href')!))) expect((await page.request.get(href)).status(), href).toBe(200);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  const small = row.locator('li a[href*="?q="]').first(), n = Number((await small.locator('small').textContent())!.match(/\d+/)![0]);
  await small.click();
  await expect(page).toHaveURL(/\?q=/);
  await expect(visible(page)).toHaveCount(n);
  await expect(page.getByRole('region', { name: 'Quartiers de Liège' })).toHaveCount(0);
});

test('cartes : quatre cases au plus sur une ligne, la dernière est « + », et les pictos s’alignent au pied', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 900 });
  await page.goto('/fr/explore/');
  const rows = await page.locator('.card .tags').evaluateAll((els) => els.map((el) => {
    const card = el.closest('.card')!;
    return { n: el.children.length, more: !!el.querySelector('.more'), foot: Math.round(card.getBoundingClientRect().bottom - el.getBoundingClientRect().bottom) };
  }));
  expect(rows.length).toBeGreaterThan(0);
  expect(Math.max(...rows.map((r) => r.n))).toBeLessThanOrEqual(4);
  expect(rows.filter((r) => r.more).every((r) => r.n === 4)).toBe(true);
  expect(new Set(rows.map((r) => r.foot)).size).toBe(1);
});

for (const width of [375, 440]) test(`cartes sur deux colonnes : photo en portrait à ${width} px`, async ({ page }) => {
  await page.setViewportSize({ width, height: 900 });
  await page.goto('/fr/belgique/liege/');
  const shapes = await page.locator('.rail .media').evaluateAll((els) => els.map((e) => e.getBoundingClientRect()).filter((r) => r.width > 0 && r.width < innerWidth * .55).map((r) => +(r.width / r.height).toFixed(1)));
  expect(shapes.length).toBeGreaterThan(3);
  expect(new Set(shapes)).toEqual(new Set([0.8]));
});

test('« Ouvert aujourd’hui » filtre la liste, vit dans l’URL et suit sur la carte', async ({ page }) => {
  await page.goto('/fr/explore/');
  const open = await page.locator('[data-results] > li').evaluateAll((l) => l.filter((li) => (li as HTMLElement).dataset.tags?.split(' ').includes('ouvert') || (li as HTMLElement).dataset.addrs?.includes('"ouvert"')).length);
  test.skip(open === 0, 'aucun café ouvert ce jour dans la base de test');
  await page.locator('[data-pick-open]').click();
  await page.locator('[data-filter="ouvert"]').click();
  await expect(page).toHaveURL(/tag=ouvert/);
  await page.locator('[data-pick-ok]').click();
  await expect(page.locator('[data-results] > li:not([hidden])')).toHaveCount(open);
  await expect(page.locator('[data-active-n]')).toContainText('Ouvert aujourd’hui');
  await expect(page.locator('[data-to-map]')).toHaveAttribute('href', /tag=ouvert/);
});

test('statut d’ouverture : sous chaque nom dès l’arrivée, tenu à jour, et « Ouvert maintenant » suit', async ({ page }) => {
  await page.clock.install({ time: new Date('2026-12-22T14:40:00Z') }); // mardi, 15 h 40 à Bruxelles
  await page.goto('/fr/explore/');
  const rows = page.locator('[data-results] > li');
  await expect(rows.locator('[data-open-status]')).toHaveCount(await rows.count());
  // Un café aux horaires choisis : 10 h à 15 h puis 16 h à 19 h.
  const slug = await page.evaluate(() => {
    const li = document.querySelector<HTMLElement>('[data-results] > li[data-hours]')!;
    li.dataset.hours = JSON.stringify({ h: [[1, '10:00', '15:00'], [1, '16:00', '19:00']], x: [] });
    return li.querySelector<HTMLElement>('[data-slug]')!.dataset.slug!;
  });
  const row = page.locator(`[data-results] > li:has([data-slug="${slug}"])`), status = row.locator('[data-open-status]');
  const now = page.locator('[data-filter="maintenant"]');
  await page.clock.runFor(61_000);
  await expect(status).toHaveText(/Fermé · Rouvre à 16\sh/);
  await now.click();
  await expect(page).toHaveURL(/tag=maintenant/);
  await expect(row).toBeHidden();
  await page.clock.runFor(19 * 60_000); // 16 h : il revient sans rien toucher
  await expect(status).toHaveText(/Ouvert jusqu’à 19\sh/);
  await expect(row).toBeVisible();
  await page.clock.runFor(150 * 60_000);
  await expect(status).toHaveAttribute('data-open-status', 'soon');
  await expect(row).toBeVisible();
  const shown = await rows.evaluateAll((l) => l.filter((li) => !(li as HTMLElement).hidden).map((li) => li.querySelector<HTMLElement>('[data-open-status]')!.dataset.openStatus));
  expect(shown.every((s) => s === 'open' || s === 'soon')).toBe(true);
  await page.clock.runFor(30 * 60_000);
  await expect(status).toHaveAttribute('data-open-status', 'closed');
  await expect(row).toBeHidden();
  await now.click();
  await expect(page).not.toHaveURL(/tag=/);
  await expect(row).toBeVisible();
  // Fermé pour un temps entre-temps : la page relue n'a plus ses horaires, l'écran gardé ne le dit plus ouvert.
  await page.evaluate((x) => { const li = document.querySelector(`[data-slug="${x}"]`)!.closest('li')!; delete li.dataset.hours; li.closest('[data-keep]')!.dispatchEvent(new Event('wc:sync')); }, slug);
  await expect(status).toHaveText('Temporairement fermé');
  // Écran laissé ouvert jusqu'à Noël : la note arrive avec le jour.
  await expect(page.locator('[data-holiday]')).toBeHidden();
  await page.clock.setFixedTime(new Date('2026-12-25T10:00:00Z'));
  await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
  await expect(page.locator('[data-holiday]')).toHaveText(/^Noël : /);
  // Et le filtre du jour ne garde aucune adresse « à confirmer » (issue 138).
  const doubt = await page.locator('[data-results] > li').evaluateAll((l) => l.filter((li) => (li as HTMLElement).dataset.tags?.split(' ').includes('ouvert') && li.querySelector<HTMLElement>('[data-open-status]')?.dataset.openStatus === 'unsure').length);
  expect(doubt).toBe(0);
  expect(await page.locator('[data-results] [data-open-status="unsure"]').count()).toBeGreaterThan(0);
});

// Retour de test du build 37 : un membre voit d'abord les cafés où il va le plus. Premier membre de scripts/e2e-prepare.ts : 36 visites.
test('tri par défaut d’un membre : ses cafés les plus visités, l’alphabet sur demande ; un invité ne voit rien de tout ça', async ({ page, context, baseURL }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-sort] option')).toHaveText(['Nom, de A à Z', 'Les plus aimés', 'Les plus visités', 'Les plus proches']);
  await expect(page.locator('[data-results] > li[data-moi]')).toHaveCount(0);

  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  const rows = () => page.locator('[data-results] > li').evaluateAll((els) => els.map((e) => ({ moi: Number((e as HTMLElement).dataset.moi), az: Number((e as HTMLElement).dataset.az) })));
  const byMe = (l: { moi: number; az: number }[]) => [...l].sort((a, b) => b.moi - a.moi || a.az - b.az);
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-sort] option').first()).toHaveText('Mes plus visités');
  await expect(page.locator('[data-sort]')).toHaveValue('');
  const mine = await rows();
  expect(mine[0].moi).toBeGreaterThan(0);
  expect(mine.at(-1)!.moi).toBe(0);
  expect(mine).toEqual(byMe(mine));
  expect(mine.map((r) => r.az)).not.toEqual([...mine.map((r) => r.az)].sort((a, b) => a - b)); // pas l'alphabet

  await page.locator('[data-sort]').selectOption('nom');
  await expect(page).toHaveURL(/tri=nom/);
  const az = (await rows()).map((r) => r.az);
  expect(az).toEqual([...az].sort((a, b) => a - b));
  await page.reload(); // le serveur rend le même ordre
  await expect(page.locator('[data-sort]')).toHaveValue('nom');
  expect((await rows()).map((r) => r.az)).toEqual(az);

  await page.locator('[data-sort]').selectOption('');
  expect(page.url()).not.toContain('tri=');
  expect(await rows()).toEqual(mine);
  await page.locator('[data-sort]').selectOption('likes');
  await page.locator('[data-sort]').selectOption('');
  expect(await rows()).toEqual(mine);
  await page.screenshot({ path: 'test-results/explore-mes-plus-visites.png' });
});
