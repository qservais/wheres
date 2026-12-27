import { expect, test, type Page } from '@playwright/test';

// Retrouver son bon avant de dépenser à nouveau : la boutique mène au bon, le portefeuille le montre avant le relevé.
// Données fictives de scripts/e2e-prepare.ts : un membre sans bon mais avec le sticker du café, un avec un bon à utiliser et un utilisé, un avec deux bons.
const SEUL = process.env.PASSPORT_COOKIE, UN = process.env.BONS_COOKIE, DEUX = process.env.ADMIN_COOKIE, CAISSE = process.env.CAISSE_COOKIE;
test.skip(!SEUL || !UN || !DEUX || !CAISSE, 'PASSPORT_COOKIE, BONS_COOKIE, ADMIN_COOKIE ou CAISSE_COOKIE absent : pas de session locale');

// WebKit n'envoie pas un cookie « Secure » en http (ecrans.spec.ts) : la session est posée sur chaque requête vers nos pages et notre API.
const as = (page: Page, value: string) => page.route((u) => /^\/(fr|api)\//.test(u.pathname), async (r) =>
  r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${value}` } }) }));
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));
const offre = (page: Page) => page.locator('.offers > li').first();
const solde = async (page: Page) => Number(await page.locator('.purse b').textContent());

test('sticker du café sans bon : rien à consulter, l’échange reste l’action', async ({ page }) => {
  await as(page, SEUL!);
  await page.goto('/fr/boutique/');
  await expect(offre(page).locator('[data-offer-sticker="owned"]')).toBeVisible();
  await expect(offre(page).locator('[data-see-bon]')).toHaveCount(0);
  await expect(offre(page).getByRole('button', { name: 'Échanger' })).toBeEnabled();
  await expect(page.locator('[data-mes-bons]')).toHaveCount(0);
});

test('un bon à utiliser : « Voir mon bon » mène à ce bon, sans rien débiter ; en reprendre un prévient d’abord', async ({ page }) => {
  await as(page, UN!);
  await page.goto('/fr/boutique/');
  const avant = await solde(page);
  await expect(page.locator('[data-mes-bons]')).toContainText('Mes bons');
  await expect(page.locator('[data-mes-bons]')).toContainText('1 à utiliser');
  const voir = offre(page).locator('[data-see-bon]');
  await expect(voir).toHaveText('Voir mon bon');
  await expect(voir).toHaveAttribute('href', '/fr/passport/portefeuille/#bon-e2ebonactif');
  await expect(offre(page).getByRole('button', { name: 'Échanger', exact: true })).toHaveCount(0);

  // L'autre bon est une action à part, annoncée avec son coût, et la feuille rappelle le bon déjà en poche.
  await offre(page).getByRole('button', { name: 'Obtenir un autre bon' }).click();
  const feuille = page.getByRole('dialog');
  await expect(feuille.locator('[data-already]')).toHaveText('Tu as déjà un bon à utiliser pour cette offre.');
  await expect(feuille).toContainText(`Échanger 120 woffees contre ce bon`);
  await feuille.getByRole('button', { name: 'Annuler' }).click();

  await voir.click();
  await expect(page).toHaveURL(/\/passport\/portefeuille\/#bon-e2ebonactif$/);
  const bon = page.locator('#bon-e2ebonactif');
  await expect(bon).toBeInViewport();
  await expect(bon.locator('[data-bon-state]')).toHaveText('À utiliser');
  await expect(bon.locator('[data-bon-code]')).toHaveText('AAAA-2222');
  await expect(bon.locator('[data-bon-got]')).toContainText('Obtenu le');
  // Rien sous la barre du bas.
  const bar = await page.locator('[data-tabbar] .tabbar').boundingBox(), box = (await bon.locator('[data-bon-code]').boundingBox())!;
  if (bar) expect(box.y + box.height).toBeLessThanOrEqual(bar.y);

  // Utilisés et expirés : à part, sous leur propre titre, sans code ; le relevé vient après les bons.
  const passes = page.locator('ul[aria-labelledby="bons-passes"] > li');
  await expect(page.locator('#bons-passes')).toHaveText('Utilisés ou expirés');
  await expect(passes).toHaveCount(1);
  await expect(passes.locator('[data-bon-state]')).toContainText('Utilisé le');
  await expect(passes.locator('[data-bon-code]')).toHaveCount(0);
  expect(await page.evaluate(() => !!(document.querySelector('#bons')!.compareDocumentPosition(document.querySelector('#releve')!) & Node.DOCUMENT_POSITION_FOLLOWING))).toBe(true);
  expect(page.url()).not.toMatch(/AAAA|2222/);

  // Consulter n'a rien coûté : même solde, même bon.
  await page.goto('/fr/boutique/');
  expect(await solde(page)).toBe(avant);
  await expect(page.locator('[data-mes-bons]')).toContainText('1 à utiliser');
});

test('plusieurs bons, pas un woffee : « Voir mes bons » les montre tous, aucun échange proposé', async ({ page }) => {
  await as(page, DEUX!);
  await page.goto('/fr/boutique/');
  const voir = offre(page).locator('[data-see-bon]');
  await expect(voir).toHaveText('Voir mes bons');
  await expect(offre(page).getByRole('button')).toHaveCount(0);
  await voir.click();
  await expect(page).toHaveURL(/\/passport\/portefeuille\/#bons$/);
  await expect(page.locator('#bons .bons').first().locator('> li')).toHaveCount(2);
  await expect(page.locator('ul[aria-labelledby="bons-passes"] > li')).toHaveCount(1);
});

test('offre avec règles : dates annoncées avant l’échange, puis la date du prochain bon', async ({ page }) => {
  const reglee = page.locator('.offers > li').nth(1);
  await as(page, UN!);
  await page.goto('/fr/boutique/');
  await reglee.getByText('Conditions').click();
  await expect(reglee.locator('details')).toContainText('Le bon sert 30 jours après l’échange. Un bon à la fois');
  await reglee.getByRole('button', { name: 'Échanger' }).click();
  const feuille = page.getByRole('dialog');
  await expect(feuille.locator('[data-expire]')).toContainText(/Valable jusqu’au \d+ \S+ \d{4}\. Passé cette date, les woffees ne sont pas rendus\./);
  await expect(feuille.locator('[data-reprise]')).toContainText(/à partir du \d+ \S+ \d{4}\./);
  await page.screenshot({ path: test.info().outputPath('feuille.png') });
  await feuille.getByRole('button', { name: 'Annuler' }).click();

  await as(page, DEUX!); // bon pris et utilisé aujourd'hui
  await page.goto('/fr/boutique/');
  await expect(reglee.getByRole('button', { name: 'Échanger' })).toBeDisabled();
  await expect(reglee.locator('.why')).toHaveText(/^Disponible à nouveau le \d+ \S+ \d{4}$/);
  await reglee.screenshot({ path: test.info().outputPath('bloquee.png') });
});

for (const width of [320, 390, 1280]) {
  test(`boutique avec un bon : rien ne déborde à ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 800 });
    await as(page, UN!);
    await page.goto('/fr/boutique/');
    await expect(offre(page).locator('[data-see-bon]')).toBeVisible();
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    // Pas de capture « page entière » : avec la série du mois, la boutique à 320 px dépasse la hauteur que WebKit sait capturer (32 767 px).
    await page.screenshot({ path: test.info().outputPath(`boutique-${width}.png`) });
    await page.goto('/fr/passport/portefeuille/#bon-e2ebonactif');
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await page.screenshot({ path: test.info().outputPath(`portefeuille-${width}.png`) });
  });
}

// Bon à code comptoir : personne ne constate son usage, le membre le déclare, depuis le bon ou après un tampon dans le café.
// Chaque test prend d'abord un bon (offre sans limite, membre à part) : il reste toujours un bon à déclarer, même rejoué ou en parallèle.
const PERISTYLE = '/fr/belgique/liege/le-peristyle/';
async function prendre(page: Page) {
  await as(page, CAISSE!);
  await page.goto('/fr/boutique/');
  const offerId = await page.locator('.offers > li').nth(2).locator('input[name="offerId"]').inputValue();
  const { id } = await page.evaluate(async (offerId) => {
    const body = new FormData();
    body.set('offerId', offerId);
    return (await fetch('/api/shop/redeem/', { method: 'POST', body, headers: { accept: 'application/json' } })).json() as Promise<{ id: string }>;
  }, offerId);
  // Tout juste échangé : le code, pas encore la question.
  await page.goto(`/fr/boutique/?echange=${id}`);
  await expect(page.locator('.got [data-bon-code]')).toHaveText('COOKIE5');
  await expect(page.locator('.got [data-bon-used]')).toHaveCount(0);
}

for (const width of [390, 320]) {
  test(`« Je l’ai utilisé » à ${width} px : une confirmation, « Annuler » ne change rien, puis le bon passe dans « Utilisés ou expirés »`, async ({ page, browserName }) => {
    await page.setViewportSize({ width, height: width === 390 ? 844 : 568 });
    await page.addInitScript(() => {
      const seen: string[] = ((window as any).__ghosts = []);
      new MutationObserver((ms) => ms.forEach((m) => {
        m.addedNodes.forEach((n) => (n as Element).classList?.contains('leaving') && seen.push('posée'));
        m.removedNodes.forEach((n) => (n as Element).classList?.contains('leaving') && seen.push('retirée'));
      })).observe(document, { childList: true, subtree: true });
    });
    const sent: string[] = [];
    page.on('request', (r) => { if (r.method() === 'POST' && new URL(r.url()).pathname === '/api/shop/used/') sent.push(r.postData() ?? ''); });
    await prendre(page);
    await page.goto('/fr/passport/portefeuille/');
    const bon = page.locator('#bons .bons').first().locator('> li').filter({ has: page.locator('[data-bon-used]') }).first();
    const id = (await bon.getAttribute('id'))!;
    await expect(bon.locator('[data-bon-state]')).toHaveText('À présenter au comptoir');
    await expect(bon.locator('[data-bon-code]')).toHaveText('COOKIE5');
    const bouton = bon.locator('[data-bon-used]');
    await expect(bouton).toHaveText('Je l’ai utilisé');
    await bouton.scrollIntoViewIfNeeded();
    const bar = await page.locator('[data-tabbar] .tabbar').boundingBox(), box = (await bouton.boundingBox())!;
    if (bar) expect(box.y + box.height).toBeLessThanOrEqual(bar.y); // rien sous la barre du bas
    expect(box.height).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await page.screenshot({ path: test.info().outputPath(`bon-${width}.png`) });

    // La feuille monte du bas (image par image), comme celle de la boutique.
    const feuille = page.getByRole('dialog');
    const tops = await page.evaluate((sel) => new Promise<number[]>((done) => {
      const out: number[] = [], sheet = document.querySelector(sel)!.closest('li')!.querySelector<HTMLElement>('[popover]')!;
      const tick = () => { out.push(Math.round(sheet.getBoundingClientRect().top)); out.length < 40 ? requestAnimationFrame(tick) : done(out); };
      document.querySelector<HTMLElement>(`${sel} [data-bon-used]`)!.click();
      requestAnimationFrame(tick);
    }), `#${id}`);
    expect(new Set(tops).size, `positions de la feuille : ${tops.join(' ')}`).toBeGreaterThan(3);
    expect(tops[0]).toBeGreaterThan(tops.at(-1)!);
    await expect(feuille).toBeVisible();
    await expect(feuille).toHaveClass(/\bsheet\b/);
    await expect.poll(() => feuille.evaluate((el) => Math.round(innerHeight - el.getBoundingClientRect().bottom))).toBe(0);
    await expect(feuille.getByRole('heading')).toHaveText('Tu as utilisé ce bon ?');
    await expect(feuille).toContainText('Ce bon passera dans « Utilisés ou expirés » et son code ne s’affichera plus.');
    expect(await feuille.evaluate((el) => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(0);
    await page.screenshot({ path: test.info().outputPath(`confirmation-${width}.png`) });

    // Annuler : la feuille redescend (dans WebKit, une copie joue la sortie), rien n'est envoyé, le code reste.
    await feuille.getByRole('button', { name: 'Annuler' }).click();
    await expect(feuille).toBeHidden();
    if (browserName === 'webkit') await expect.poll(() => page.evaluate(() => (window as any).__ghosts)).toEqual(['posée', 'retirée']);
    expect(sent).toEqual([]);
    await expect(bon.locator('[data-bon-code]')).toHaveText('COOKIE5');

    await bouton.click();
    await feuille.getByRole('button', { name: 'Je l’ai utilisé' }).click();
    const range = page.locator(`ul[aria-labelledby="bons-passes"] > #${id}`);
    await expect(range.locator('[data-bon-state]')).toContainText('Utilisé le', { timeout: 15_000 }); // un envoi puis une page entière
    await expect(range.locator('[data-bon-code], [data-bon-used]')).toHaveCount(0);
    await expect(page).toHaveURL(/\/passport\/portefeuille\/$/);
    expect(sent).toHaveLength(1);
    await range.scrollIntoViewIfNeeded();
    await page.screenshot({ path: test.info().outputPath(`utilise-${width}.png`) });
  });

  test(`ticket d’un tampon à ${width} px : « Tu as utilisé ton bon ? » dans le café du bon seulement, « Oui » le range`, async ({ page }) => {
    await page.setViewportSize({ width, height: width === 390 ? 844 : 568 });
    await prendre(page);
    const question = page.locator('[data-ticket] form[data-bon-used]');
    // Ailleurs, ou sans tampon confirmé : rien n'est demandé.
    await page.goto('/fr/belgique/liege/8grams-store/?visite=confirmed&ticket=5000-5000#ticket');
    await expect(page.locator('[data-ticket]')).toBeVisible();
    await expect(question).toHaveCount(0);
    await page.goto(`${PERISTYLE}?visite=declared&ticket=5000-5000#ticket`);
    await expect(page.locator('[data-ticket]')).toBeVisible();
    await expect(question).toHaveCount(0);

    await page.goto(`${PERISTYLE}?visite=confirmed&ticket=5000-5000#ticket`);
    await expect(question).toContainText('Tu as utilisé ton bon «\u00a0Un cookie offert\u00a0»\u00a0?');
    await expect(question).toContainText('son code ne s’affichera plus');
    const oui = question.getByRole('button', { name: 'Oui, je l’ai utilisé' });
    await expect(page.locator('[data-moment]')).toHaveCount(0); // « Tamponné ! » est reparti
    await oui.scrollIntoViewIfNeeded();
    const bar = await page.locator('[data-tabbar] .tabbar').boundingBox(), box = (await oui.boundingBox())!;
    if (bar) expect(box.y + box.height).toBeLessThanOrEqual(bar.y);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await page.screenshot({ path: test.info().outputPath(`ticket-${width}.png`) });
    await oui.click();
    await expect(question.getByRole('status')).toHaveText('C’est noté. Ton bon est rangé dans « Utilisés ou expirés ».');
    await expect(oui).toHaveCount(0);
    await expect(page.locator('[data-ticket]')).toBeVisible(); // le ticket reste, la page n'a pas été rechargée
    await page.screenshot({ path: test.info().outputPath(`ticket-note-${width}.png`) });
  });
}

test('bon à code unique : aucun bouton, le café le valide', async ({ page }) => {
  await as(page, UN!);
  await page.goto('/fr/passport/portefeuille/');
  await expect(page.locator('#bon-e2ebonactif [data-bon-code]')).toHaveText('AAAA-2222');
  await expect(page.locator('[data-bon-used]')).toHaveCount(0);
});
