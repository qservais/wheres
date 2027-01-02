import { expect, test, type Page } from '@playwright/test';

// La barre du bas et son grain laissent toujours une commande entière (issue 219) : au repos, chaque ligne est au-dessus de la barre ou dessous ;
// replié et arrêté, le grain ne reste sur aucun bouton ni aucun lien. Plus ce que la une propose : l'adresse d'abord, le masque du jour et son retour.
const DHAB = process.env.DHAB_COOKIE, MARDI = new Date('2026-12-22T10:00:00Z');
test.beforeEach(({}, info) => { test.skip(info.project.name !== 'mobile', 'la barre du bas est au téléphone ; les tailles sont posées ici'); });

async function habitue(page: Page, baseURL: string) {
  const { hostname: domain } = new URL(baseURL);
  await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI.toISOString(), domain, path: '/' }, { name: '__Secure-better-auth.session_token', value: DHAB!, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.clock.setFixedTime(MARDI);
}
/** Ce que la une laisse entre le haut de la barre et le bas de l'écran : un nom, une phrase ou un bouton coupé, ou qui dépasse sous elle. */
const sousLaBarre = (page: Page) => page.evaluate(() => {
  const haut = Math.min(...['.dock .tabbar', '.dock .stamp'].map((s) => document.querySelector(s)!.getBoundingClientRect().top));
  return [...document.querySelectorAll<HTMLElement>('main .une:not([hidden]) :is(a, button, h2, p, .etiq)')].filter((e) => e.innerText?.trim() && e.checkVisibility({ visibilityProperty: true }) && !e.closest('[inert]')).filter((e) => {
    const g = document.createRange(); g.selectNodeContents(e);
    const r = (e.matches('.act') ? e : g).getBoundingClientRect();
    return r.height > 0 && r.top < innerHeight && r.bottom > haut + 1;
  }).map((e) => e.innerText);
});
/** Les commandes à cheval sur le haut de la barre. Un bouton plein compte en entier, un lien par son texte. */
const aCheval = (page: Page) => page.evaluate(() => {
  const haut = Math.min(...['.dock .tabbar', '.dock .stamp'].map((s) => document.querySelector(s)!.getBoundingClientRect().top));
  return [...document.querySelectorAll<HTMLElement>('main .une :is(a, button), main .rappel :is(a, button)')].filter((e) => e.checkVisibility({ visibilityProperty: true }) && !e.closest('[inert]')).filter((e) => {
    const g = document.createRange(); g.selectNodeContents(e);
    const r = (e.matches('.act') ? e : g).getBoundingClientRect();
    return r.height > 0 && r.height < 120 && r.top < haut - 1 && r.bottom > haut + 1;
  }).map((e) => e.innerText);
});
const sousLeGrain = (page: Page) => page.evaluate(() => {
  const dock = document.querySelector('.dock')!;
  if (!dock.classList.contains('is-collapsed')) return null;
  const t = dock.querySelector('.tabbar')!.getBoundingClientRect(), x = t.left + t.width / 2, y = t.top + t.height / 2, R = t.width / 2;
  return { taille: Math.round(t.width), touche: [...document.querySelectorAll<HTMLElement>('main :is(a, button)')].filter((e) => e.checkVisibility({ visibilityProperty: true }) && !e.closest('[popover]')).filter((e) => {
    const rects: DOMRect[] = e.matches('.act') ? [e.getBoundingClientRect()] : [], w = document.createTreeWalker(e, NodeFilter.SHOW_TEXT);
    while (w.nextNode()) if (w.currentNode.nodeValue!.trim()) { const g = document.createRange(); g.selectNodeContents(w.currentNode); rects.push(...g.getClientRects()); }
    return rects.some((r) => r.height < 90 && Math.max(r.left - x, 0, x - r.right) ** 2 + Math.max(r.top - y, 0, y - r.bottom) ** 2 < R * R);
  }).map((e) => e.innerText) };
});

test('une seule ville : son nom à gauche, la loupe, le signet et Moi à droite', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/fr/');
  // Le guide peut n'avoir qu'une ville : son nom est alors un paragraphe, plus un bouton.
  await page.evaluate(() => { const b = document.querySelector('.vb-ville')!, p = document.createElement('p'); p.className = 'vb-ville'; p.innerHTML = b.querySelector('.vb-nom')!.outerHTML; b.replaceWith(p); });
  const [barre, outils] = await Promise.all(['.vb', '.vb-outils'].map((s) => page.locator(s).boundingBox()));
  expect(Math.abs(barre!.x + barre!.width - outils!.x - outils!.width)).toBeLessThan(6);
});

for (const [width, height] of [[320, 568], [375, 553], [375, 667], [390, 664], [390, 844], [430, 932]]) test(`${width} × ${height} : rien à moitié sous la barre, rien sous le grain à l’arrêt`, async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.setViewportSize({ width, height });
  await page.goto('/fr/');
  await page.evaluate(() => document.fonts.ready);
  await expect.poll(() => aCheval(page)).toEqual([]);
  await expect.poll(() => sousLaBarre(page)).toEqual([]);
  await expect(page.locator('.une .act-main')).toBeInViewport({ ratio: 1 }); // « Voir le café » tient au premier écran, Safari et ses deux barres comprises
  const fin = await page.evaluate(() => document.querySelector('.ac')!.getBoundingClientRect().bottom - innerHeight);
  let replie = 0;
  for (let y = 150; y < fin; y += 130) {
    await page.evaluate((to) => scrollTo(0, to), y);
    await expect.poll(async () => (await sousLeGrain(page))?.touche ?? [], { message: `arrêt à ${y}` }).toEqual([]);
    const g = await sousLeGrain(page);
    if (g) { replie++; expect(g.taille).toBeGreaterThanOrEqual(44); }
  }
  expect(replie).toBeGreaterThan(5);
  // Rouverte, la barre reprend sa place et sa taille.
  await page.getByRole('button', { name: 'Ouvrir la navigation' }).click();
  await expect(page.locator('.dock .stamp')).toBeInViewport({ ratio: 1 });
  expect((await page.locator('.dock .tabbar').boundingBox())!.width).toBeGreaterThan(280);
});

test('texte à 200 % : une colonne, rien hors de l’écran, aucun mot coupé', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto('/fr/');
  await page.addStyleTag({ content: 'html { font-size: 200% !important; }' });
  await expect.poll(() => page.evaluate(() => [...document.querySelectorAll<HTMLElement>('main .ac :is(a, button, h1, h2, h3, p, strong, span)')].filter((e) => e.checkVisibility({ visibilityProperty: true }) && !e.closest('.visually-hidden, [popover]') && [...e.childNodes].some((n) => n.nodeType === 3 && n.nodeValue!.trim())).filter((e) => {
    const g = document.createRange(); g.selectNodeContents(e);
    const r = g.getBoundingClientRect();
    return r.width > 0 && (r.right > innerWidth + 1 || r.left < -1);
  }).map((e) => e.innerText))).toEqual([]);
  // Un mot tient sur une ligne : « PREMIER » ne devient jamais « PREMIE / R ».
  expect(await page.evaluate(() => [...document.querySelectorAll('main .ac h2')].flatMap((h) => {
    const w = document.createTreeWalker(h, NodeFilter.SHOW_TEXT), out: string[] = [];
    while (w.nextNode()) for (const m of w.currentNode.nodeValue!.matchAll(/[\p{L}\d’']+/gu)) { const g = document.createRange(); g.setStart(w.currentNode, m.index); g.setEnd(w.currentNode, m.index + m[0].length); if (new Set([...g.getClientRects()].map((r) => Math.round(r.top))).size > 1) out.push(m[0]); }
    return out;
  }))).toEqual([]);
});

test('texte à 200 % : les libellés de la barre restent entiers', async ({ page }) => {
  for (const width of [320, 390]) {
    await page.setViewportSize({ width, height: 700 });
    await page.goto('/fr/');
    await page.addStyleTag({ content: 'html { font-size: 200% !important; }' });
    const cases = await page.locator('.dock .tab').evaluateAll((l) => l.map((t) => { const g = document.createRange(); g.selectNodeContents(t.querySelector('span')!); const a = g.getBoundingClientRect(), b = t.getBoundingClientRect(); return Math.round(Math.min(a.left - b.left, b.right - a.right)); }));
    for (const marge of cases) expect(marge).toBeGreaterThanOrEqual(-1);
  }
});

test('sur une fiche, le grain replié ne bouge pas quand rien n’est dessous', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto('/fr/belgique/liege/grain-liege/');
  const dock = page.locator('main .dock'), places: string[] = [];
  await page.evaluate(() => scrollTo(0, 420));
  await expect(dock).toHaveClass(/is-collapsed/);
  for (let i = 0; i < 8; i++) {
    await page.waitForTimeout(220);
    places.push(await dock.locator('.tabbar').evaluate((b) => b.style.getPropertyValue('--gx') + b.style.getPropertyValue('--gy')));
    await page.evaluate(() => scrollBy(0, 3));
  }
  expect(new Set(places).size).toBeLessThanOrEqual(3); // 24 px de défilement : il s'écarte peut-être d'une ligne, il ne va pas et vient plus
});

// Un dessin ne sort jamais de l'écran (`overflow-x: clip` le cacherait aux autres contrôles) et ne se pose jamais sur le titre.
const dessins = (page: Page) => page.evaluate(() => {
  const w = document.createTreeWalker(document.querySelector('.une:not([hidden]) h1')!, NodeFilter.SHOW_TEXT), titres: DOMRect[] = [], out: string[] = [];
  while (w.nextNode()) if (w.currentNode.nodeValue!.trim() && !w.currentNode.parentElement!.closest('[inert]')) { const g = document.createRange(); g.selectNodeContents(w.currentNode); titres.push(...g.getClientRects()); }
  for (const i of document.querySelectorAll('.une:not([hidden]) :is(.esc-timbre, .esc-pose, .car-pose, .id-pose, .poste, .tirage)')) {
    const a = i.getBoundingClientRect(), m = a.width * .06; // l'air du dessin et l'inclinaison
    if (a.width && (a.right > innerWidth + 10 || a.left < -10)) out.push(`hors de l'écran : ${i.className}`);
    if (!i.matches('.poste, .tirage')) for (const r of titres) if (r.right > a.left + m && r.left < a.right - m && r.bottom - r.height * .2 > a.top + m && r.top + r.height * .2 < a.bottom - m) out.push(`sur le titre : ${i.className}`);
  }
  return out;
});
// À 0 h 11, le premier arrêt avait un long nom et « Fermé · Rouvre à 9h » : plus haute que 130 px, sa ligne n'était plus comptée et passait sous la barre.
test('escale : un premier arrêt au long nom, fermé, ne passe pas sous la barre', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.route((u) => u.searchParams.has('escale'), async (r) => {
    const rep = await r.fetch(), html = await rep.text();
    await r.fulfill({ response: rep, body: html.replace(/(<strong data-ligne-nom[^>]*>)[^<]*/, '$1Un café au très long nom (rue des Mineurs)').replace(/(class="ligne[\s\S]*?data-open-text[^>]*>)[^<]*/, '$1Fermé · Rouvre demain à 9h30') });
  });
  for (const [width, height] of [[360, 740], [360, 800], [375, 812], [390, 844]]) {
    await page.setViewportSize({ width, height });
    await page.goto('/fr/?ville=liege&escale');
    await expect(page.locator('.esc-ligne')).toContainText('très long nom');
    await page.evaluate(() => document.fonts.ready);
    await expect.poll(() => sousLaBarre(page), { message: `${width} × ${height}` }).toEqual([]);
  }
});
for (const ville of ['liege', 'namur', 'maastricht']) test(`escale à ${ville} : aucun dessin hors de l’écran ni sur le titre, rien sous la barre`, async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  for (const [width, height] of [[320, 568], [360, 800], [375, 812], [390, 664], [390, 844], [430, 932], [768, 1024], [1024, 768], [1100, 800], [1280, 800]]) {
    await page.setViewportSize({ width, height });
    await page.goto(`/fr/?ville=${ville}&escale`);
    await page.evaluate(() => document.fonts.ready);
    await expect.poll(() => dessins(page), { message: `${width} × ${height}` }).toEqual([]);
    if (width < 1024) await expect.poll(() => sousLaBarre(page), { message: `${width} × ${height}` }).toEqual([]);
  }
});

test('hors ligne : un bandeau le dit, il pousse l’Accueil sans rien couvrir, et repart au retour du réseau', async ({ page, context }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/fr/');
  const bandeau = page.locator('[data-hors]'), titre = page.locator('.une h1');
  expect((await bandeau.boundingBox())!.height).toBe(0);
  const photo = page.locator('.une [data-cede]:visible').first(), haute = () => photo.evaluate((x: HTMLElement) => x.offsetHeight);
  await page.evaluate(() => document.fonts.ready.then(() => new Promise(requestAnimationFrame)));
  const pleine = await haute();
  await context.setOffline(true);
  await expect(bandeau).toHaveText(/Hors ligne/);
  await expect.poll(async () => (await bandeau.boundingBox())!.height).toBeGreaterThan(30);
  const [a, b] = [(await bandeau.boundingBox())!, (await titre.boundingBox())!];
  expect(a.y + a.height).toBeLessThan(b.y);
  await expect.poll(() => sousLaBarre(page)).toEqual([]);
  expect(await haute()).toBeLessThanOrEqual(pleine); // le bandeau pousse la page, il ne la recompose pas
  const heure = page.locator('.une [data-open-text]').first();
  await expect(heure).toHaveText(/^Horaire enregistré : /);
  await context.setOffline(false);
  await expect.poll(async () => (await bandeau.boundingBox())!.height).toBe(0);
  await expect(bandeau).toHaveText('');
  await expect(heure).not.toHaveText(/enregistré/);
});

test('hors ligne, sur la carte : le bandeau reste lisible, la carte commence dessous', async ({ page, context }) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte]')).toBeVisible();
  await context.setOffline(true);
  const bandeau = page.locator('[data-hors]');
  await expect(bandeau).toHaveText(/Hors ligne/);
  await expect.poll(async () => { const [a, b] = [(await bandeau.boundingBox())!, (await page.locator('[data-carte]').boundingBox())!]; return a.height > 30 && b.y >= a.y + a.height - 1; }).toBe(true);
  await context.setOffline(false);
  await expect.poll(async () => (await bandeau.boundingBox())!.height).toBe(0);
});

test('hors ligne : bandeau à moitié sorti de l’écran, le refus se lit dans l’avis', async ({ page, context }) => {
  await page.goto('/fr/');
  await page.waitForLoadState('networkidle');
  await context.setOffline(true);
  await expect.poll(async () => (await page.locator('[data-hors]').boundingBox())!.height).toBeGreaterThan(30);
  await page.evaluate(() => scrollTo(0, 14));
  await page.locator('.une .act-main').evaluate((a: HTMLAnchorElement) => { a.href = '/fr/belgique/liege/get-your-mug-carmes/'; a.click(); });
  await expect(page.locator('[data-net]')).toHaveText(/Pas de connexion/);
});

test('hors ligne : l’avis ne couvre pas le bouton touché, puis s’en va', async ({ page, context }) => {
  await page.setViewportSize({ width: 375, height: 667 });
  await page.goto('/fr/');
  await page.waitForLoadState('networkidle');
  await context.setOffline(true);
  await expect.poll(async () => (await page.locator('[data-hors]').boundingBox())!.height).toBeGreaterThan(30);
  await expect.poll(() => sousLaBarre(page)).toEqual([]); // le bandeau a poussé la page, la une s'est recalée
  const voir = page.locator('.une .act-main');
  await voir.evaluate((a: HTMLAnchorElement) => { a.href = '/fr/belgique/liege/get-your-mug-carmes/'; }); // une adresse pas encore lue d'avance
  await voir.click();
  const net = page.locator('[data-hors]'); // le bandeau est à l'écran : c'est lui qui répond, aucun avis par-dessus
  await expect(net).toHaveText(/Pas de connexion/);
  await expect(page.locator('[data-net]')).toBeEmpty();
  await expect(page.locator('main')).toHaveCount(1);
  const [a, b] = [(await net.boundingBox())!, (await voir.boundingBox())!];
  expect(a.y + a.height).toBeLessThan(b.y);
  await expect(net).toHaveText(/Hors ligne/, { timeout: 9000 });
});

test('le premier tampon s’enregistre là où on l’explique : la même feuille que la barre', async ({ page }) => {
  await page.goto('/fr/');
  const b = page.getByRole('button', { name: 'Tamponner sur place' });
  await b.scrollIntoViewIfNeeded();
  await b.click();
  await expect(page.locator('#tampon')).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Où es-tu ?' })).toBeFocused();
  await page.keyboard.press('Escape');
  await expect(page.locator('#tampon')).toBeHidden();
  await expect(b).toBeFocused();
});

test('« Dans ton carnet » finie, page restée ouverte : l’Accueil se relit', async ({ page }) => {
  await page.goto('/fr/');
  await page.waitForLoadState('networkidle');
  const relu = page.waitForRequest((r) => new URL(r.url()).pathname === '/fr/' && r.method() === 'GET');
  await page.evaluate(() => { document.querySelector<HTMLElement>('main [data-une]')!.dataset.jusqua = new Date(Date.now() - 1000).toISOString(); document.dispatchEvent(new Event('visibilitychange')); });
  await relu;
});

test.describe('habitué', () => {
  test.skip(!DHAB, 'DHAB_COOKIE absent : pas de membre avec une habitude');
  test.beforeEach(({ page, baseURL }) => habitue(page, baseURL!));

  test('l’adresse d’abord : « Voir le café » au niveau du nom, les deux autres envies à égalité', async ({ page }) => {
    await page.goto('/fr/');
    const infos = page.locator('.id-infos [data-on]'), voir = infos.getByRole('link', { name: 'Voir le café' }), nom = infos.getByRole('heading');
    const [a, b] = [(await voir.boundingBox())!, (await nom.boundingBox())!];
    expect(Math.abs(a.y + a.height / 2 - b.y - b.height / 2)).toBeLessThan(24);
    expect(a.height).toBeGreaterThanOrEqual(44);
    await expect(voir).toHaveAttribute('href', (await nom.getByRole('link').getAttribute('href'))!);
    const autres = page.locator('.id-gestes [data-on] button');
    await expect(autres).toHaveCount(2);
    const fonds = await autres.evaluateAll((l) => l.map((x) => getComputedStyle(x).backgroundColor + getComputedStyle(x).fontWeight));
    expect(fonds[0]).toBe(fonds[1]);
    await expect(page.locator('.une .act-main:visible')).toHaveCount(1);
  });

  test('l’idée d’un autre jour ou d’une autre ville ne replie rien', async ({ page }) => {
    for (const lue of [{ idee: 'dhab', ville: 'liege', jour: 'Mon Dec 21 2026' }, { idee: 'dhab', ville: 'namur', jour: MARDI.toDateString() }]) {
      await page.goto('/fr/methode/');
      await page.evaluate((v) => sessionStorage.setItem('wc:une', JSON.stringify(v)), lue);
      await page.goto('/fr/explore/');
      await expect(page.locator('[data-dhab-panel]:not([hidden]) .dhab-card')).toBeVisible();
      await expect(page.getByRole('button', { name: /Retrouver mon idée/ })).toBeHidden();
    }
  });

  test('premier écran, Safari et ses deux barres : l’adresse, sa raison et son horaire au-dessus de la barre', async ({ page }) => {
    for (const [width, height] of [[375, 553], [390, 664], [430, 740]]) {
      await page.setViewportSize({ width, height });
      await page.goto('/fr/');
      await expect.poll(() => sousLaBarre(page), { message: `${width} × ${height}` }).toEqual([]);
      for (const sel of ['.voir-nom', '.phrase', '[data-statut]']) await expect(page.locator(`.id-infos [data-on] ${sel}`)).toBeInViewport({ ratio: 1 });
      // Changer d'envie ne déplace rien et ne coupe rien : la place est celle de la phrase la plus longue.
      const y = (await page.locator('.id-gestes').boundingBox())!.y;
      for (const envie of ['different', 'surprise']) {
        const b = page.locator(`.id-gestes [data-on] [data-envie="${envie}"]`);
        if (!(await b.count())) continue;
        await b.evaluate((x: HTMLElement) => x.click());
        await expect.poll(() => dessins(page), { message: `${envie} ${width} × ${height}` }).toEqual([]);
        await expect.poll(() => sousLaBarre(page), { message: `${envie} ${width} × ${height}` }).toEqual([]);
        expect((await page.locator('.id-gestes').boundingBox())!.y).toBeCloseTo(y, 0);
      }
    }
  });

  test('masquée pour aujourd’hui, elle se rappelle depuis le magazine ; le réglage durable est à part', async ({ page }) => {
    await page.goto('/fr/');
    await expect(page.getByRole('link', { name: 'Régler les suggestions' })).toHaveAttribute('href', '/fr/profil/parametres/#comme-dhab');
    await page.getByRole('button', { name: 'Masquer pour aujourd’hui' }).click();
    await expect(page.locator('[data-une="magazine"]')).toBeVisible();
    await page.getByRole('button', { name: 'La revoir' }).click();
    await expect(page.locator('[data-une="dhab"]')).toBeVisible();
  });

  test('de sa une à Explorer : la suggestion tient en une ligne, qui rouvre l’idée choisie', async ({ page }) => {
    await page.goto('/fr/');
    await page.locator('.id-gestes [data-on] button').last().click();
    const nom = await page.locator('.id-infos [data-on] h2').innerText();
    await page.locator('.liens').getByRole('link', { name: /^Explorer/ }).click();
    await page.waitForURL('**/fr/explore/**');
    const ligne = page.getByRole('button', { name: /Retrouver mon idée/ });
    await expect(ligne).toBeVisible();
    await expect(page.locator('.dhab-panels')).toBeHidden();
    expect((await ligne.innerText()).toLowerCase()).toContain(nom.toLowerCase().split(/\s/)[0]);
    await ligne.click();
    await expect(page.locator('[data-dhab-panel]:not([hidden]) .dhab-card')).toBeVisible();
    await expect(page.locator('[data-dhab-pick][aria-pressed="true"]')).not.toHaveText('Comme d’hab');
    // La même ligne referme.
    await expect(ligne).toHaveAttribute('aria-expanded', 'true');
    await ligne.click();
    await expect(page.locator('.dhab-panels')).toBeHidden();
    await expect(ligne).toBeFocused();
  });
});
