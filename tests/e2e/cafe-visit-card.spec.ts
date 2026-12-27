import { test, expect, type Page } from '@playwright/test';

// Fiche café (issue 207) : deux actions en pilule (Y aller | Tamponner / Encore un tampon), « À visiter » en signet sur la photo, ticket Miel dès le premier passage.
// Règle : un seul CTA de visite visible à la fois. La barre du bas (mobile) porte toujours retour + Passeport, et garde
// le CTA de visite tant que la rangée n'est pas entièrement dégagée entre l'en-tête et la barre. Desktop : pas de barre.
const FICHE = '/fr/belgique/liege/8grams-store/';
const MAIN = /Tamponner|Encore un tampon|Confirmer sur place|Tamponner mon passeport/;

const barMain = (page: Page) => page.locator('[data-tabbar] .tabbar').locator('a:visible, button:visible').filter({ hasText: MAIN });
/** CTA de visite réellement à l'écran (dans la fenêtre, ni caché). */
const onScreen = (page: Page) => page.evaluate((src) => [...document.querySelectorAll<HTMLElement>('a, button')].filter((el) => {
  const r = el.getBoundingClientRect(), cs = getComputedStyle(el);
  return new RegExp(src).test(el.textContent ?? '') && r.height > 0 && r.bottom > 0 && r.top < innerHeight && cs.visibility !== 'hidden';
}).length, MAIN.source);

async function oneCta(page: Page) {
  for (const y of [0, 400, 800, 1600, 99999]) {
    await page.evaluate((v) => scrollTo(0, v), y);
    await page.waitForTimeout(350);
    expect(await onScreen(page), `défilement ${y}`).toBeLessThanOrEqual(1);
  }
  await page.locator('.trio').scrollIntoViewIfNeeded();
  await expect(page.locator('[data-cafe-actions]')).toHaveAttribute('data-inline-cta', 'in');
  await expect(barMain(page)).toHaveCount(0);
  await page.evaluate(() => scrollTo(0, document.body.scrollHeight));
  await expect(page.locator('[data-cafe-actions]')).toHaveAttribute('data-inline-cta', 'out');
  await page.mouse.wheel(0, -40); // la barre se rouvre en remontant un peu
  await expect(barMain(page)).toHaveCount(1);
}

test('rangée de 2 actions : même hauteur (54 px du kit), alignées, jusqu’à 320 px ; « À visiter » est le signet de la photo, cible de 44 px', async ({ page }) => {
  for (const width of [320, 390, 430]) {
    await page.setViewportSize({ width, height: 800 });
    await page.goto(FICHE);
    const boxes = await page.locator('.trio .act:visible').evaluateAll((els) => els.map((e) => e.getBoundingClientRect().toJSON()));
    expect(boxes, `${width}px`).toHaveLength(2);
    for (const b of boxes) { expect(b.height).toBeGreaterThanOrEqual(52); expect(Math.abs(b.top - boxes[0].top)).toBeLessThan(1); expect(Math.abs(b.height - boxes[0].height)).toBeLessThan(1); }
    expect(boxes[1].right).toBeLessThanOrEqual(width);
    expect(boxes[1].width).toBeGreaterThan(boxes[0].width); // l'action principale est la plus large
    const fav = page.locator('.hero-tools').getByRole('link', { name: 'À visiter' }), box = (await fav.boundingBox())!;
    expect(Math.min(box.width, box.height)).toBeGreaterThanOrEqual(44);
    await expect(fav).toHaveAttribute('href', `/fr/connexion/?next=${encodeURIComponent(FICHE)}`);
  }
});

test('« J’y suis » : seulement au café, et seulement si la position est déjà permise', async ({ page, context }) => {
  const go = page.locator('.trio .visit-btn.go');
  await page.addInitScript(() => { const real = navigator.geolocation.getCurrentPosition.bind(navigator.geolocation); (window as any).reads = 0; navigator.geolocation.getCurrentPosition = (...a) => { (window as any).reads++; real(...a); }; });
  await page.goto(FICHE);
  const [lat, lon] = await page.locator('[data-cafe-actions]').evaluate((el) => [Number((el as HTMLElement).dataset.lat), Number((el as HTMLElement).dataset.lon)]);
  await page.waitForTimeout(400);
  await expect(go).toHaveText('Tamponner'); // pas permise : ni question, ni lecture
  expect(await page.evaluate(() => (window as any).reads)).toBe(0);
  await context.grantPermissions(['geolocation']);
  await context.setGeolocation({ latitude: lat + 0.0005, longitude: lon, accuracy: 20 }); // une cinquantaine de mètres
  await page.reload();
  await expect(go).toHaveText("J'y suis");
  await context.setGeolocation({ latitude: lat + 0.01, longitude: lon, accuracy: 20 }); // parti, puis retour dans l'app
  await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
  await expect(go).toHaveText('Tamponner');
  await context.setGeolocation({ latitude: lat, longitude: lon, accuracy: 900 }); // trop imprécis pour l'affirmer
  await page.reload();
  await expect.poll(() => page.evaluate(() => (window as any).reads)).toBe(1);
  await expect(go).toHaveText('Tamponner');
});

test('invité : CTA « Tamponner » vers la connexion avec retour, un seul visible ; plus de panneau « Mon passage ici »', async ({ page }) => {
  await page.goto(FICHE);
  await expect(page.getByRole('heading', { name: 'Mon passage ici' })).toHaveCount(0);
  await expect(page.locator('.trio').getByRole('link', { name: 'Tamponner' })).toHaveAttribute('href', `/fr/connexion/?next=${encodeURIComponent(FICHE)}`);
  await oneCta(page);
});

test('QR scanné sans compte : libellé court « Tamponner » jamais tronqué, premier gain annoncé en woffees', async ({ page }) => {
  for (const width of [320, 375, 390]) {
    await page.setViewportSize({ width, height: 800 });
    await page.goto(`${FICHE}?scan=1`);
    const label = page.locator('.trio .visit-btn.go > span');
    await expect(label).toHaveText('Tamponner');
    expect(await label.evaluate((el) => el.scrollWidth - el.clientWidth), `${width}px`).toBeLessThanOrEqual(0);
    await expect(page.locator('.flash.scan')).toContainText(/Ton premier tampon confirmé sur place rapporte \d+ woffees/);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  }
});

test('barre du bas : retour à gauche (libellé quand la rangée est visible) et Passeport ; en haut, le retour rond de la photo', async ({ page }) => {
  await page.goto(FICHE);
  const back = page.locator('.dock [data-context-back]');
  await expect(back).toBeVisible();
  await expect(back).toHaveAttribute('href', '/fr/belgique/liege/');
  await expect(back).toHaveAccessibleName(/Retour : Liège/);
  await expect(page.locator('.dock').getByRole('link', { name: 'Passeport' })).toBeVisible();
  // Issue 207 : le retour est aussi un rond posé sur la photo, même destination, nom accessible entier.
  const top = page.locator('.back-row [data-context-back]');
  await expect(top).toBeVisible();
  await expect(top).toHaveAttribute('href', '/fr/belgique/liege/');
  await expect(top).toHaveAccessibleName(/Retour : Liège/);
  const round = (await top.boundingBox())!;
  expect([Math.round(round.width), Math.round(round.height)]).toEqual([44, 44]);
  // Le contenu de fin de page reste au-dessus de la barre.
  await page.evaluate(() => scrollTo(0, document.body.scrollHeight));
  const [dock, last] = await Promise.all([page.locator('.dock .tabbar').boundingBox(), page.locator('footer a').last().boundingBox()]);
  expect(last!.y + last!.height).toBeLessThanOrEqual(dock!.y + 1);
});

test('desktop : rangée dans l’aside, pas de barre fixe', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 900 });
  await page.goto(FICHE);
  await expect(page.locator('[data-tabbar] .tabbar')).toBeHidden();
  const [side, main] = await Promise.all([page.locator('[data-side]').boundingBox(), page.locator('h1').boundingBox()]);
  expect(side!.x).toBeGreaterThan(main!.x + main!.width / 2);
});

test('un seul chemin vers l’itinéraire : « Y aller » ; l’adresse complète reste lisible dans les infos', async ({ page }) => {
  await page.goto(FICHE);
  await expect(page.getByRole('button', { name: /Itinéraire/ })).toHaveCount(0);
  await expect(page.locator('.facts')).toContainText(/Adresse.+4\d{3} Liège/);
  await page.getByRole('button', { name: /Y aller/ }).first().click();
  await expect(page.locator('.go-there-menu')).toBeVisible();
});

// Session locale signée (compte de test t-lea) dans PASSPORT_COOKIE.
test.describe('connecté', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.beforeEach(async ({ context, baseURL }) => {
    await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  });
  test('état du jour au plus une fois, un seul ticket du passeport, un seul CTA, signet « À visiter » avec son état', async ({ page }) => {
    await page.goto(FICHE);
    // Plus de « Pas encore visité » ni de compteur sous la rangée : seul l'état du jour s'y dit, le reste est dans le ticket Miel.
    const status = page.locator('.status-line .p-status:visible');
    expect(await status.count()).toBeLessThanOrEqual(1);
    if (await status.count()) await expect(status).toHaveText(/aujourd/);
    await expect(page.locator('progress:visible')).toHaveCount(0);
    expect(await page.locator('[data-pass-ticket]').count()).toBeLessThanOrEqual(1);
    const fav = page.locator('.hero-tools').getByRole('button', { name: 'À visiter' });
    await expect(fav).toHaveAttribute('aria-pressed', /^(true|false)$/);
    expect(Math.min(...Object.values((await fav.boundingBox())!).slice(2))).toBeGreaterThanOrEqual(44);
    await oneCta(page);
  });
  test('café déjà visité un autre jour : ticket Miel « N passages », « Dernier le … », passeport de la ville ; onglet Journal ; un invité ne reçoit rien', async ({ page, browser }) => {
    const deja = '/fr/belgique/liege/balio-cafe/'; // visites datées du compte de test (scripts/e2e-prepare.ts), jamais tamponné par ces tests
    await page.goto(deja);
    const ticket = page.locator('[data-pass-ticket]');
    await expect(ticket.locator('[data-visit-count]')).toHaveText(/^\d+ passages$/); // le statut de chaque passage reste au journal (issue 114)
    await expect(ticket.locator('[data-last-visit]')).toHaveText(/^Dernier le (1er|\d{1,2}) \S+( \d{4})?$/);
    await expect(ticket.getByRole('link', { name: /Passeport de Liège/ })).toHaveAttribute('href', '/fr/passport/');
    await expect(ticket.locator('.pt-n')).toHaveText(/^\d+\s\/\s\d+$/);
    for (const a of await ticket.getByRole('link').all()) expect((await a.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    // Le haut du ticket mène au journal de ce café : l'onglet, rendu par le serveur, avec un passage par ligne et la porte vers le journal entier.
    await ticket.getByRole('link', { name: /passages/ }).click();
    await expect(page).toHaveURL(/balio-cafe\/\?vue=journal#vues$/);
    await expect(page.locator('.seg a[aria-current="page"]')).toHaveText('Journal');
    expect(await page.locator('.passes li').count()).toBeGreaterThan(1);
    await expect(page.getByRole('link', { name: /Ouvrir dans mon journal/ })).toHaveAttribute('href', /\/fr\/passport\/journal\/\?cafe=/);
    await page.goBack();
    await expect(page.locator('.seg a[aria-current="page"]')).toHaveText('Infos');
    const guest = await (await browser.newContext()).newPage();
    await guest.goto(`${deja}?vue=journal`);
    expect(await guest.content()).not.toMatch(/Dernier (passage|le)|data-last-visit|data-pass-|Journal<|class="passes/);
    await guest.context().close();
  });
  test('position déjà permise : l’explication de la lecture de position ne se répète plus', async ({ page, context, browserName }) => {
    test.skip(browserName === 'webkit', 'les permissions de Playwright n’existent pas dans WebKit');
    await context.grantPermissions(['geolocation']);
    await page.goto(FICHE);
    await expect.poll(() => page.locator('[data-geo-note]').evaluateAll((notes) => notes.length > 0 && notes.every((n) => (n as HTMLElement).hidden))).toBe(true);
  });

  test('lecture de la position : cachée d’origine, relue à l’ouverture de la feuille et au retour au premier plan', async ({ page, context, browserName }) => {
    const html = await (await page.request.get(FICHE)).text(); // pas d'éclair si la réponse tarde
    expect(html).toContain('data-geo-note hidden');
    expect(html).not.toMatch(/data-geo-note(?! hidden)/);
    test.skip(browserName === 'webkit', 'les permissions de Playwright n’existent pas dans WebKit');
    await page.goto(FICHE);
    const go = page.locator('.trio .visit-btn.go');
    test.skip(!(await go.isVisible()), 'visite du jour déjà consignée');
    await go.click();
    const note = page.locator('.sheet:popover-open [data-geo-note]');
    await expect(note).toBeVisible(); // pas encore permise : dite une fois
    await context.grantPermissions(['geolocation']); // accordée dans les réglages, puis retour sur la fiche
    await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
    await expect(note).toBeHidden();
    await context.clearPermissions(); // retirée ensuite
    await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
    await expect(note).toBeVisible();
  });

  test('feuille de visite : deux parcours + « Ajouter une visite passée » ; refus de position → rien envoyé', async ({ page }) => {
    await page.goto(FICHE);
    const go = page.locator('.trio .visit-btn.go');
    test.skip(!(await go.isVisible()), 'visite du jour déjà consignée');
    const posts: string[] = [];
    page.on('request', (r) => { if (r.method() === 'POST' && r.url().includes('/api/visits')) posts.push(r.url()); });
    await go.click();
    const sheet = page.locator('.sheet:popover-open');
    await expect(sheet.getByRole('button', { name: /Noter ma visite/ })).toBeVisible();
    // Retour de test : tamponner ne demande que les deux boutons. Ni note ni photo ici (elles sont dans le ticket), la date repliée dessous.
    await expect(sheet.locator('textarea, input[type=file]')).toHaveCount(0);
    // Issue 198 : pas de mode d'emploi sous les boutons ; la lecture de la position se dit une fois, tant qu'elle n'est pas permise.
    await expect(sheet.locator('.paths small')).toHaveCount(0);
    await expect(sheet.locator('.paths button')).toHaveText(['Confirmer sur place', 'Noter ma visite']);
    await expect(sheet.locator('[data-geo-note]')).toBeVisible();
    const day = sheet.locator('input[name=visitedOn]');
    await expect(day).toBeHidden();
    // Une seule mesure, dans la même image : la feuille est encore en train de monter.
    const gap = await sheet.evaluate((el) => el.querySelector('.paths button')!.getBoundingClientRect().top - el.querySelector('h2')!.getBoundingClientRect().bottom);
    expect(gap, 'le premier bouton suit le titre').toBeLessThan(48);
    await sheet.getByText('Un autre jour ?').click();
    await expect(day).toBeVisible();
    await expect(day).toHaveValue(/^\d{4}-\d{2}-\d{2}$/);
    await sheet.getByRole('button', { name: /Confirmer sur place/ }).click(); // pas de permission : refus
    await expect(sheet.locator('[data-status]')).toContainText('la noter sans confirmation');
    expect(posts).toHaveLength(0);
    await sheet.getByRole('button', { name: 'Ajouter une visite passée' }).click();
    await expect(page.locator('.sheet:popover-open').getByRole('heading', { name: 'Ajouter une visite passée' })).toBeVisible();
  });

  // Ticket de tampon : la réponse de l'API est simulée (rien n'est écrit), le ticket lui-même est rendu par le serveur.
  // Fenêtre 1-2 : aucune écriture du journal n'y tombe, donc pas de ligne de gain ; les lignes sont couvertes par tests/integration/gamification.test.ts.
  const TICKET = 'visite=declared&ticket=1-2';
  test('après un tampon : le ticket se pose sous la rangée, reste plus de 10 s, se range au bouton ; l’objectif suivant reprend sa place', async ({ page }) => {
    test.setTimeout(180_000);
    await page.route('**/api/visits/', (r) => r.fulfill({ json: { visit: { visitedOn: '2000-01-01' }, newBadges: [], woffees: 0, confirmed: false, ticket: { status: 'declared', from: 1, to: 2 } } }));
    await page.goto(FICHE);
    const go = page.locator('.trio .visit-btn.go');
    test.skip(!(await go.isVisible()), 'visite du jour déjà consignée');
    await go.click();
    const live = page.locator('.cafe-actions [data-ticket-slot][aria-live="polite"]');
    await live.evaluate((el) => { (el as HTMLElement & { kept?: true }).kept = true; });
    await page.locator('.sheet:popover-open').getByRole('button', { name: /Noter ma visite/ }).click();
    const ticket = page.locator('.cafe-actions [data-ticket]');
    await expect(ticket.getByRole('heading', { name: 'Visite notée' })).toBeVisible({ timeout: 60_000 });
    // Annoncé aux lecteurs d'écran : le ticket entre dans la région vivante déjà présente, elle n'est pas remplacée.
    expect(await live.evaluate((el) => (el as HTMLElement & { kept?: true }).kept && el.querySelector('[data-ticket]') !== null)).toBe(true);
    await expect(page.locator('[data-next]')).toBeHidden(); // un seul objet : l'objectif suivant est dans le ticket, pas en double
    await page.waitForTimeout(10_500); // plus de minuterie
    await expect(ticket).toBeVisible();
    const close = ticket.getByRole('link', { name: 'Ranger le ticket' });
    await close.scrollIntoViewIfNeeded();
    expect((await close.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    for (const el of await ticket.locator('.tk-next a, .tk-next button').all()) expect((await el.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await close.click();
    await expect(ticket).toHaveCount(0);
    // Rangé : s'il y a un défi entamé, il reste sous la rangée avec son lien.
    const next = page.locator('.cafe-actions > [data-next]');
    if (await next.getAttribute('hidden') === null) {
      await expect(next).toBeVisible();
      expect((await next.getByRole('link').boundingBox())!.height).toBeGreaterThanOrEqual(44);
    }
  });

  // Note et photo : proposées dans le ticket, une fois le passage enregistré (visite e2eun0 du compte de test, scripts/e2e-prepare.ts).
  const NOTED = `${FICHE}?visite=confirmed&ticket=5000-5000-e2eun0#ticket`;
  test('ticket : « Une note, une photo ? » replié, envoyé sur place ; rien de vide, un échec garde la saisie', async ({ page }) => {
    const sent: string[] = [];
    let fail = true;
    await page.route('**/api/visits/*/note/', (r) => { sent.push(r.request().postData() ?? ''); return fail ? r.abort('internetdisconnected') : r.fulfill({ json: { ok: true } }); });
    await page.goto(NOTED);
    const more = page.locator('[data-ticket] .tk-more'), status = more.locator('[data-note-status]');
    await expect(more.locator('textarea')).toBeHidden();
    await more.locator('summary').click();
    await expect(more.locator('textarea')).toHaveValue('Un flat white, en terrasse.'); // la note du passage, relue avant d'être remplacée
    await expect(status).toBeHidden();
    await more.locator('textarea').fill('');
    await more.getByRole('button', { name: 'Enregistrer' }).click();
    await expect(status).toHaveText('Écris une note ou choisis une photo.');
    expect(sent).toHaveLength(0);
    await more.locator('textarea').fill('Un filtre, au comptoir.');
    await more.getByRole('button', { name: 'Enregistrer' }).click();
    await expect(status).toHaveText('Connexion perdue : rien n’est enregistré. Réessaie.');
    await expect(more.locator('textarea')).toHaveValue('Un filtre, au comptoir.');
    fail = false;
    await more.getByRole('button', { name: 'Enregistrer' }).click();
    await expect(status).toHaveText('Enregistré dans ton journal.');
    expect(sent).toHaveLength(2);
    expect(sent[1]).toContain('Un filtre, au comptoir.');
    await expect(page).toHaveURL(/ticket=5000-5000-e2eun0/); // on reste sur la fiche, le ticket aussi
    for (const el of await more.locator('textarea, input[type=file], button').all()) expect((await el.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  });

  test('photo de visite : réduite à 1 600 px en JPEG avant l’envoi, jamais l’originale', async ({ page }) => {
    let sent: Buffer | null = null;
    await page.route('**/api/visits/*/note/', (r) => {
      sent = r.request().postDataBuffer();
      return r.fulfill({ json: { ok: true } });
    });
    await page.goto(NOTED);
    // Une « photo de téléphone » fabriquée dans la page : 4 000 × 3 000, bruitée pour peser lourd.
    const original = Buffer.from(await page.evaluate(() => {
      const c = Object.assign(document.createElement('canvas'), { width: 4000, height: 3000 });
      const g = c.getContext('2d')!;
      for (let i = 0; i < 4000; i++) { g.fillStyle = `hsl(${(i * 37) % 360} 60% ${30 + (i % 40)}%)`; g.fillRect((i * 131) % 4000, (i * 71) % 3000, 300, 200); }
      return c.toDataURL('image/jpeg', 0.95).split(',')[1];
    }), 'base64');
    const more = page.locator('[data-ticket] .tk-more');
    await more.locator('summary').click();
    await more.locator('input[name=photo]').setInputFiles({ name: 'IMG_0001.jpg', mimeType: 'image/jpeg', buffer: original });
    await more.getByRole('button', { name: 'Enregistrer' }).click();
    await expect.poll(() => sent).not.toBeNull();
    const body = sent!;
    expect(body.includes('filename="photo.jpg"')).toBe(true);
    expect(body.length).toBeLessThan(original.length / 2);
    // Dimensions lues dans l'en-tête JPEG (segment SOF) de la photo envoyée.
    let i = body.indexOf(Buffer.from([0xff, 0xd8])) + 2;
    while (![0xc0, 0xc1, 0xc2].includes(body[i + 1])) i += 2 + body.readUInt16BE(i + 2);
    expect([body.readUInt16BE(i + 7), body.readUInt16BE(i + 5)]).toEqual([1600, 1200]);
  });

  test.describe('sans JS', () => {
    test.use({ javaScriptEnabled: false });
    test('note envoyée par le formulaire classique : le ticket revient avec le volet ouvert, la note et sa confirmation', async ({ page }) => {
      // Vrai envoi : la note semée est renvoyée telle quelle, le `next` du formulaire ramène au ticket.
      await page.goto(NOTED);
      await page.locator('[data-ticket] .tk-more summary').click();
      await page.locator('[data-ticket] .tk-more').getByRole('button', { name: 'Enregistrer' }).click();
      await expect(page).toHaveURL(/ticket=5000-5000-e2eun0&note=ok#ticket$/);
      const more = page.locator('[data-ticket] .tk-more');
      await expect(more.locator('textarea')).toBeVisible();
      await expect(more.locator('small').first()).toHaveText('Ta note pour ce passage. La vider ne l’efface pas.');
      await expect(more.locator('textarea')).toHaveValue('Un flat white, en terrasse.');
      await expect(more.locator('[data-note-status]')).toHaveText('Enregistré dans ton journal.');
    });
    test('retour du formulaire classique : le même ticket, rendu par le serveur, avec l’objectif de « À portée de main » ; « Ranger » revient à la fiche', async ({ page }) => {
      test.setTimeout(180_000);
      expect((await page.goto('/fr/passport/'))!.status()).toBe(200);
      const reach = page.locator('a[data-reach-id]');
      const href = (await reach.count()) ? await reach.getAttribute('href') : null;
      await page.goto('/fr/passport/journal/?vue=cafes');
      const cafe = (await page.locator('main a[href^="/fr/belgique/"]').first().getAttribute('href'))!;
      await page.goto(`${cafe}?${TICKET}#ticket`);
      const ticket = page.locator('[data-ticket="declared"]');
      await expect(ticket.getByRole('heading', { name: 'Visite notée' })).toBeVisible();
      await expect(ticket.locator('.tk-notes')).toContainText(/Ton \d+e passage ici\.|Ton \d+(er|e) café à /);
      if (href) await expect(ticket.locator('.tk-next a').first()).toHaveAttribute('href', href);
      await ticket.getByRole('link', { name: 'Ranger le ticket' }).click();
      await expect(page).toHaveURL(new RegExp(`${cafe}$`));
      await expect(page.locator('[data-ticket]')).toHaveCount(0);
      if (href) await expect(page.locator('[data-next]').getByRole('link')).toHaveAttribute('href', href);
    });
  });
});

for (const width of [320, 390]) test(`barre à ${width} px : l’action reste tant que la rangée est masquée, même en partie ; dégagée, deux sorties nommées`, async ({ page }) => {
  await page.setViewportSize({ width, height: 440 }); // petit écran : la rangée arrive sous la barre (fiche plein cadre : elle est plus haut qu'avant)
  await page.goto(FICHE);
  const root = page.locator('[data-cafe-actions]'), row = page.locator('.trio');
  /** Pose le bas de la rangée à `gap` px au-dessus du haut de la barre (négatif : dessous). */
  const put = async (gap: number) => {
    await page.evaluate((g) => { const r = document.querySelector('.trio')!.getBoundingClientRect(), d = document.querySelector('.dock')!.getBoundingClientRect(); scrollBy({ top: r.bottom - d.top + g, behavior: 'instant' }); }, gap);
    await page.waitForTimeout(250);
  };
  await put(-20);
  await expect(root).toHaveAttribute('data-inline-cta', 'out');
  await put(30);
  await expect(root).toHaveAttribute('data-inline-cta', 'in');
  await expect(page.locator('.dock')).toHaveClass(/is-collapsed/);
  for (let i = 0; i < 3; i++) { await page.evaluate(() => scrollBy({ top: -7, behavior: 'instant' })); await page.waitForTimeout(120); } // remonter un peu rouvre la barre
  await expect(page.locator('.dock')).not.toHaveClass(/is-collapsed/);
  await page.waitForTimeout(900); // elle finit de s'étirer
  await expect(root).toHaveAttribute('data-inline-cta', 'in');
  await expect(page.locator('.dock [data-label]')).toHaveText('Liège'); // le passage par le grain ne change pas le libellé
  const exits = [page.locator('.dock [data-context-back]'), page.locator('.dock .pp')];
  const [a, b] = await Promise.all(exits.map(async (e) => (await e.boundingBox())!));
  expect(Math.abs(a.width - b.width)).toBeLessThanOrEqual(1);
  expect(Math.min(a.height, b.height)).toBeGreaterThanOrEqual(44);
  for (const e of exits) await expect(e.locator('span').last()).toHaveCSS('opacity', '1');
  await expect(exits[1]).toContainText('Passeport');
  // Sous l'en-tête aussi : rangée juste dégagée, deux sorties ; entamée, l'action revient.
  await page.evaluate(() => { const r = document.querySelector('.trio')!.getBoundingClientRect(), h = document.querySelector('.site-header')!.getBoundingClientRect(); scrollBy({ top: r.top - h.bottom - 5, behavior: 'instant' }); });
  await page.waitForTimeout(400);
  await expect(root).toHaveAttribute('data-inline-cta', 'in');
  await page.evaluate(() => { const r = document.querySelector('.trio')!.getBoundingClientRect(), h = document.querySelector('.site-header')!.getBoundingClientRect(); scrollBy({ top: r.top - h.bottom + 15, behavior: 'instant' }); });
  await expect(root).toHaveAttribute('data-inline-cta', 'out');
  expect(await row.count()).toBe(1);
});
