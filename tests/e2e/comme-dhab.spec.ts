import { expect, test, type Page } from '@playwright/test';

// « Comme d’hab ? », phase 2 (issue 190) : une seule adresse au-dessus de la liste d'Explorer, pour un membre qui a une habitude ce jour-là.
// Données fictives (scripts/e2e-prepare.ts) : trois mardis de suite dans le même café. L'heure est figée des deux côtés : le cookie
// `wc_maintenant` pour le rendu du serveur de dev, l'horloge de la page pour le téléphone. Le moteur est prouvé par tests/unit/habitudes.test.ts.
const DHAB = process.env.DHAB_COOKIE, SANS = process.env.PASSPORT_COOKIE;
test.skip(!DHAB || !SANS, 'DHAB_COOKIE ou PASSPORT_COOKIE absent : pas de session locale');

const MARDI = new Date('2026-12-22T10:00:00Z'); // 11 h à Bruxelles
const EXPLORE = '/fr/explore/';
const block = (page: Page) => page.locator('[data-dhab]');
/** L'envie montrée : une seule à la fois (issue 191). */
const shown = (page: Page) => block(page).locator('[data-dhab-panel]:not([hidden])');

/** Connecte la page et fige l'heure. WebKit n'envoie pas un cookie « Secure » en http : la session y est ajoutée à chaque requête. */
async function membre(page: Page, baseURL: string, session = DHAB!) {
  const { hostname: domain, origin } = new URL(baseURL);
  await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI.toISOString(), domain, path: '/' }]);
  if (page.context().browser()!.browserType().name() !== 'webkit') await page.context().addCookies([{ name: '__Secure-better-auth.session_token', value: session, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  else await page.route((u) => u.origin === origin && /^\/(fr|api)\//.test(u.pathname), async (r) => {
    const jar = (await page.context().cookies(origin)).map((c) => `${c.name}=${c.value}`);
    await r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: [...jar, `__Secure-better-auth.session_token=${session}`].join('; ') } }) });
  });
  await page.clock.setFixedTime(MARDI);
}
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));

test('membre avec une habitude : une adresse, sa raison, son ouverture et « Y aller »', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await expect(block(page)).toHaveCount(1);
  await expect(block(page).getByRole('heading', { name: 'Comme d’hab ?' })).toBeVisible();
  await expect(shown(page).locator('.dhab-why')).toHaveText('3 passages un mardi en trois mois.');
  await expect(shown(page).locator('[data-open-status]')).toHaveAttribute('data-open-status', 'open');
  await expect(block(page).locator('.dhab-shut')).toHaveCount(0);
  await expect(shown(page).locator('[data-distance]')).toBeHidden(); // aucune distance sans position demandée
  // La suggestion est au-dessus de la liste, qui reste entière.
  const y = (l: ReturnType<Page['locator']>) => l.evaluate((el) => el.getBoundingClientRect().top);
  expect(await y(block(page))).toBeLessThan(await y(page.locator('.toolbar')));
  await expect(block(page).getByRole('button', { name: 'Masquer pour aujourd’hui' })).toBeInViewport(); // 390 × 844 : visible sans défiler
  expect(await page.locator('[data-results] > li:not([hidden])').count()).toBeGreaterThan(10);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);

  await block(page).getByRole('button', { name: 'Y aller' }).click();
  await expect(page.locator('#go-dhab:popover-open a').first()).toBeVisible();
});

test('invité, ou membre sans habitude : Explorer comme aujourd’hui', async ({ page, baseURL, browser }) => {
  const guest = await (await browser.newContext({ baseURL })).newPage();
  const res = await guest.goto(EXPLORE);
  expect(res!.headers()['cache-control']).toBe('public, s-maxage=300');
  await expect(guest.locator('[data-dhab]')).toHaveCount(0);
  await expect(guest.locator('[data-dhab-slot]')).toBeHidden();
  await guest.context().close();

  await membre(page, baseURL!, SANS!);
  const mine = await page.goto(EXPLORE);
  expect(mine!.headers()['cache-control']).toBe('private, no-store');
  await expect(block(page)).toHaveCount(0);
  expect(await page.locator('[data-results] > li:not([hidden])').count()).toBeGreaterThan(10);
});

test('un filtre posé : la suggestion se tait, puis revient', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(`${EXPLORE}?tag=maintenant`);
  await expect(block(page)).toHaveCount(0); // le serveur ne la calcule pas sur une liste filtrée
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await page.getByRole('combobox', { name: 'Chercher un café, une rue ou un quartier' }).fill('zzzz');
  await expect(block(page)).toBeHidden();
  await page.getByRole('combobox', { name: 'Chercher un café, une rue ou un quartier' }).fill('');
  await expect(block(page)).toBeVisible();
});

test('« Masquer pour aujourd’hui » : elle repart par son masque et ne revient pas, ni au rechargement ni au retour sur la liste', async ({ page, baseURL, context }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  // La sortie est un masque net (clip-path), jamais un fondu.
  await page.evaluate(() => document.querySelector('[data-dhab]')!.addEventListener('animationstart', (e) => { (window as never as { out: string }).out = (e as AnimationEvent).animationName; }));
  await block(page).getByRole('button', { name: 'Masquer pour aujourd’hui' }).click();
  await expect(block(page)).toHaveCount(0);
  expect(await page.evaluate(() => (window as never as { out: string }).out)).toContain('dhab-out');
  expect((await context.cookies()).find((c) => c.name === 'wc_dhab')).toMatchObject({ value: expect.stringMatching(/^2026-12-22T/), httpOnly: true });

  await page.locator('[data-results] > li:not([hidden]) a.hit').first().click();
  await expect(page).not.toHaveURL(/\/explore\//);
  await page.goBack();
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);
  await page.reload();
  await expect(block(page)).toHaveCount(0);
});

test('retour sur la liste : la suggestion affichée suit ce que le serveur dit maintenant', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await shown(page).locator('a.hit').click();
  await expect(page).not.toHaveURL(/\/explore\//);
  // Pendant qu'il est sur la fiche, la suggestion cesse d'exister côté serveur (ici masquée ; après un tampon, c'est le même chemin).
  expect(await page.evaluate(() => fetch('/api/comme-dhab/', { method: 'POST', body: new FormData(), headers: { accept: 'application/json' } }).then((r) => r.ok))).toBe(true);
  await page.goBack();
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);
});

test('sans JavaScript : le formulaire masque et ramène sur la liste', async ({ browser, baseURL, browserName }) => {
  test.skip(browserName === 'webkit', 'session par cookie Secure : Chromium seulement');
  const page = await (await browser.newContext({ javaScriptEnabled: false, baseURL, viewport: { width: 390, height: 844 } })).newPage();
  const { hostname: domain } = new URL(baseURL!);
  await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI.toISOString(), domain, path: '/' }, { name: '__Secure-better-auth.session_token', value: DHAB!, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await block(page).getByRole('button', { name: 'Masquer pour aujourd’hui' }).click();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await expect(block(page)).toHaveCount(0);
  await page.context().close();
});

// Phase 3 (issue 191) : trois envies depuis la suggestion, une seule carte à la fois.
test('trois envies sur les mêmes données : trois adresses différentes, une carte à la fois, la liste et l’adresse intactes', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  const picks = block(page).getByRole('group', { name: 'Ton envie du moment' }).getByRole('button'), name = () => shown(page).locator('a.hit').innerText();
  await expect(picks).toHaveText(['Comme d’hab', 'Un peu différent', 'Surprends-moi']);
  await expect(picks.nth(0)).toHaveAttribute('aria-pressed', 'true');
  const listed = await page.locator('[data-results] > li:not([hidden])').count(), seen = [await name()];
  // Le changement passe par les deux masques, à la sortie comme à l'entrée (leur tracé est prouvé plus bas).
  await page.evaluate(() => { const w = window as never as { anims: string[] }; w.anims = []; document.querySelector('[data-dhab]')!.addEventListener('animationstart', (e) => w.anims.push((e as AnimationEvent).animationName)); });
  for (const [i, why] of [[1, /^(Pas encore dans ton passeport|Dans ton passeport)/], [2, /^(Pas encore dans ton passeport|Dans ton passeport)/]] as const) {
    await picks.nth(i).click();
    await expect(picks.nth(i)).toHaveAttribute('aria-pressed', 'true');
    await expect(shown(page)).toHaveCount(1);
    await expect(shown(page)).toHaveAttribute('data-dhab-panel', ['dhab', 'different', 'surprise'][i]);
    await expect(shown(page).locator('.dhab-why')).toHaveText(why);
    await expect(shown(page).locator('[data-open-status]')).toHaveAttribute('data-open-status', 'open'); // jamais une adresse fermée
    seen.push(await name());
    await expect(block(page).locator('.dhab-card:visible')).toHaveCount(1); // pas trois cartes empilées
  }
  expect(new Set(seen).size).toBe(3);
  expect(await page.evaluate(() => (window as never as { anims: string[] }).anims)).toEqual(expect.arrayContaining(['dhab-out', 'dhab-in']));
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  expect(await page.locator('[data-results] > li:not([hidden])').count()).toBe(listed);
  await expect(block(page).getByRole('button', { name: 'Masquer pour aujourd’hui' })).toBeInViewport();
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);
  await shown(page).getByRole('button', { name: 'Y aller' }).click();
  await expect(page.locator('#go-surprise:popover-open a').first()).toBeVisible();
});

test('une envie dont l’adresse n’est plus ouverte pour sûr : sa carte laisse la place à la phrase d’épuisement', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await block(page).getByRole('button', { name: 'Surprends-moi' }).click();
  await expect(shown(page).locator('a.hit')).toBeVisible();
  // L'heure passe pour cette adresse seulement : ses horaires relus disent « fermé ».
  await page.evaluate(() => { const p = document.querySelector<HTMLElement>('[data-dhab-panel="surprise"]')!; p.dataset.hours = JSON.stringify({ h: [], x: [] }); p.closest('[data-explore]')!.dispatchEvent(new Event('wc:tick')); });
  await expect(shown(page).locator('.dhab-none')).toHaveText('Rien d’autre d’ouvert pour sûr en ce moment.');
  await expect(shown(page).locator('a.hit, .go-there')).toHaveCount(0);
  await expect(shown(page).getByRole('button', { name: 'Masquer pour aujourd’hui' })).toBeVisible();
  await expect(block(page).getByRole('button', { name: 'Comme d’hab', exact: true })).toBeVisible();
});

test('sans JavaScript : chaque envie recharge la liste avec la sienne', async ({ browser, baseURL, browserName }) => {
  test.skip(browserName === 'webkit', 'session par cookie Secure : Chromium seulement');
  const page = await (await browser.newContext({ javaScriptEnabled: false, baseURL, viewport: { width: 390, height: 844 } })).newPage();
  const { hostname: domain } = new URL(baseURL!);
  await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI.toISOString(), domain, path: '/' }, { name: '__Secure-better-auth.session_token', value: DHAB!, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.goto(EXPLORE);
  await block(page).getByRole('button', { name: 'Surprends-moi' }).click();
  await expect(page).toHaveURL(/\/fr\/explore\/\?dhab=surprise$/);
  await expect(shown(page)).toHaveAttribute('data-dhab-panel', 'surprise');
  await expect(block(page).getByRole('button', { name: 'Surprends-moi' })).toHaveAttribute('aria-pressed', 'true');
  await expect(block(page).locator('.dhab-card:visible')).toHaveCount(1);
  await page.context().close();
});

test('le masque se déroule vraiment : à mi-course la carte est à moitié couverte, à la sortie comme à l’entrée', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await expect(shown(page)).toBeVisible();
  // Une copie vide du panneau, mise en pause à mi-course : `clip-path: none` d'un côté ferait sauter le masque d'un coup (Chromium comme WebKit).
  const half = (cls: string) => page.evaluate((cls) => {
    const p = document.querySelector('[data-dhab-panel]:not([hidden])')!, el = p.cloneNode(false) as HTMLElement;
    el.style.height = '100px'; el.classList.add(cls); p.parentElement!.appendChild(el);
    const a = el.getAnimations()[0], t = a.effect!.getComputedTiming();
    a.pause(); a.currentTime = Number(t.duration) / 2;
    const clip = getComputedStyle(el).clipPath, ease = t.easing;
    el.remove();
    return { clip, ease };
  }, cls);
  for (const cls of ['leaving', 'entering']) {
    const pct = Number((await half(cls)).clip.match(/^inset\(0(?:px)? 0(?:px)? ([\d.]+)%/)?.[1]);
    expect(pct, cls).toBeGreaterThan(2);
    expect(pct, cls).toBeLessThan(98);
  }
});

test('mouvement réduit : l’envie change tout de suite', async ({ page, baseURL }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await block(page).getByRole('button', { name: 'Un peu différent' }).click();
  await expect(shown(page)).toHaveAttribute('data-dhab-panel', 'different', { timeout: 150 });
});

test('retour d’une fiche : l’envie choisie est encore là', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await block(page).getByRole('button', { name: 'Surprends-moi' }).click();
  await expect(shown(page)).toHaveAttribute('data-dhab-panel', 'surprise');
  const name = await shown(page).locator('a.hit').textContent();
  await shown(page).locator('a.hit').click();
  await expect(page).not.toHaveURL(/\/explore\//);
  await page.goBack();
  await expect(page.locator('[data-results]')).toBeVisible();
  // Le routeur relit la liste derrière : le bloc reposé par le serveur ne ramène pas « Comme d'hab ».
  await page.evaluate(() => document.querySelector('[data-explore]')!.dispatchEvent(new Event('wc:sync')));
  await expect(shown(page)).toHaveAttribute('data-dhab-panel', 'surprise');
  await expect(shown(page).locator('a.hit')).toHaveText(name!);
  await expect(block(page).getByRole('button', { name: 'Surprends-moi' })).toHaveAttribute('aria-pressed', 'true');
});

// Phase 4 (issue 192) : le réglage durable et l'espacement, sur l'appareil. Aucune notification système.
const PARAMS = '/fr/profil/parametres/';
/** Change de jour des deux côtés : le rendu du serveur de dev et l'horloge de la page. */
async function le(page: Page, baseURL: string, iso: string) {
  await page.context().addCookies([{ name: 'wc_maintenant', value: iso, domain: new URL(baseURL).hostname, path: '/' }]);
  await page.clock.setFixedTime(new Date(iso));
}
/** Ouvre Explorer et attend que la suggestion ait été comptée comme vue. */
async function vue(page: Page) {
  const told = page.waitForResponse((r) => r.url().endsWith('/api/comme-dhab/') && r.status() === 204);
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await told;
}

test('Paramètres : coupées, elles le restent à la réouverture ; rallumées, elles reviennent', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(PARAMS);
  const sw = page.locator('input[type=checkbox][name=dhab]');
  await expect(sw).toBeChecked();
  await page.locator('#comme-dhab .track').click();
  await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
  await expect(page.locator('#prefs .msg.ok')).toHaveText('Préférences enregistrées.');
  await expect(sw).not.toBeChecked();
  await page.goto(EXPLORE);
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);
  // Réouverture : le réglage est sur l'appareil, pas dans la page.
  await page.reload();
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);

  await page.goto(PARAMS);
  await expect(sw).not.toBeChecked();
  await page.locator('#comme-dhab .track').click();
  await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
  await expect(sw).toBeChecked();
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
});

test('Repartir de zéro : plus d’habitude tant que rien de neuf, et ça s’annule', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(PARAMS);
  await page.getByRole('button', { name: 'Repartir de zéro' }).click();
  await expect(page.locator('#dhab-zero .msg.ok')).toHaveText('Tes habitudes repartent de zéro. Ton passeport n’a pas bougé.');
  await expect(page.locator('#dhab-zero p').last()).toContainText('Seuls tes passages après le mardi 22 décembre comptent');
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);
  await page.goto(EXPLORE);
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);

  await page.goto(PARAMS);
  await page.getByRole('button', { name: 'Annuler la remise à zéro' }).click();
  await expect(page.locator('#dhab-zero .msg.ok')).toContainText('Remise à zéro annulée');
  await expect(page.getByRole('button', { name: 'Repartir de zéro' })).toBeVisible();
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
});

test('vue trois mardis sans y toucher : elle se tait une semaine, puis revient', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  for (const jour of ['2026-12-22', '2026-12-29', '2027-01-05']) {
    await le(page, baseURL!, `${jour}T10:00:00Z`);
    await vue(page);
  }
  // Ces signaux ne sont pas des actions : les écrans gardés par le routeur restent valables.
  expect((await page.context().cookies()).some((c) => c.name === 'wc_rev')).toBe(false);
  // Le troisième jour, elle reste là si on rouvre la liste.
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await le(page, baseURL!, '2027-01-12T10:00:00Z');
  await page.goto(EXPLORE);
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);
  await le(page, baseURL!, '2027-01-19T10:00:00Z');
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
});

test('un geste sur la suggestion : le compte repart de zéro', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  for (const jour of ['2026-12-22', '2026-12-29', '2027-01-05']) {
    await le(page, baseURL!, `${jour}T10:00:00Z`);
    await vue(page);
    const told = page.waitForResponse((r) => r.url().endsWith('/api/comme-dhab/') && r.status() === 204);
    await block(page).getByRole('button', { name: 'Un peu différent' }).click();
    await told;
  }
  await le(page, baseURL!, '2027-01-12T10:00:00Z');
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
});
