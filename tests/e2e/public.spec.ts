import { execFileSync } from 'node:child_process';
import { test, expect } from '@playwright/test';

// Requiert la base locale seedée : wrangler d1 migrations apply DB --local && wrangler d1 execute DB --local --file migrations/seed/liege.sql
const d1 = (sql: string) => execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--command', sql], { stdio: 'pipe' });

test.describe('pages publiques', () => {
  test('accueil : recherche ville, « Autour de moi » ne demande la position qu’au clic', async ({ page, context }) => {
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation({ latitude: 50.6455, longitude: 5.5734 });
    await page.addInitScript(() => {
      (window as any).__geo = 0;
      const orig = navigator.geolocation.getCurrentPosition.bind(navigator.geolocation);
      navigator.geolocation.getCurrentPosition = (...a: Parameters<typeof orig>) => { (window as any).__geo++; return orig(...a); };
    });
    await page.goto('/fr/');
    await expect(page.getByRole('combobox', { name: /Chercher un café/ })).toBeVisible();
    const nearby = page.getByRole('link', { name: 'Autour de moi' });
    await expect(nearby).toBeVisible();
    await page.waitForTimeout(500);
    expect(await page.evaluate(() => (window as any).__geo)).toBe(0);
    await nearby.click();
    await page.waitForURL('**/fr/explore/');
    // La position ne passe jamais par l'URL ; la liste est triée par distance.
    expect(page.url()).not.toMatch(/50\.64|5\.57/);
    await expect(page.getByText('Trié par distance')).toBeVisible();
  });

  test('accueil invité : guide de spécialité, Liège et son vrai nombre de cafés, une seule action Miel, cache public', async ({ page }) => {
    const res = await page.goto('/fr/');
    expect(res?.headers()['cache-control']).toBe('public, s-maxage=300');
    await expect(page).toHaveTitle("Where's Coffee? Les meilleurs cafés et coffee shops, ville par ville");
    const hero = page.locator('.hero');
    await expect(hero.locator('.eyebrow')).toHaveText('Le guide indépendant des cafés de spécialité');
    await expect(hero.locator('.lede')).toContainText('À Liège pour commencer : 37 cafés');
    await expect(hero.locator('.art-count')).toHaveText('37 cafés');
    await expect(hero.getByRole('link', { name: 'Aucun établissement ne paie pour figurer dans le guide.' })).toHaveAttribute('href', '/fr/methode/');
    await expect(page.locator('main :is(.act-main, .btn-cta)')).toHaveText(['Explorer Liège']);
    await expect(page.locator('[data-resume]')).toHaveCount(0); // bandeau de reprise : membres seulement
    // Premier écran (390 × 844) : l'action et l'image du kit sont là sans défiler.
    for (const sel of ['.act-main', '.hero-art img']) await expect(hero.locator(sel).first()).toBeInViewport({ ratio: 1 });
  });

  test('accueil : « À découvrir à Liège » ne montre que des cafés de Liège, « Tout voir » mène à la ville', async ({ page }) => {
    await page.goto('/fr/');
    const picks = page.locator('section.picks');
    await expect(picks.locator('#picks-title')).toHaveText('À découvrir à Liège');
    await expect(picks.getByRole('link', { name: 'Tout voir' })).toHaveAttribute('href', '/fr/belgique/liege/');
    const hrefs = await picks.locator('.grid a').evaluateAll((l) => l.map((a) => a.getAttribute('href') ?? ''));
    expect(hrefs.length).toBeGreaterThan(0);
    expect(hrefs.length % 2).toBe(0);
    for (const h of hrefs) expect(h).toMatch(/^\/fr\/belgique\/liege\/[^/]+\/$/);
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  });

  test('accueil : titre, envies et noms de café gardent l’interligne commun (1.12), l’accent d’une deuxième ligne ne touche plus la première', async ({ page }) => {
    await page.goto('/fr/');
    for (const sel of ['.hero h1', '.envies a > span:first-child', '.card .name']) {
      expect(await page.locator(sel).first().evaluate((el) => { const c = getComputedStyle(el); return parseFloat(c.lineHeight) / parseFloat(c.fontSize); }), sel).toBeCloseTo(1.12, 2);
    }
    // « CAFÉ PRÉFÉRÉ. » sous « PROCHAIN » : le haut de l'accent (mesuré au canevas) reste à plus de 5 px du pied de la ligne du dessus.
    const gap = await page.locator('.hero h1').evaluate(async (h) => {
      await document.fonts.ready;
      const c = getComputedStyle(h), cv = document.createElement('canvas').getContext('2d')!;
      cv.font = `${c.fontWeight} ${c.fontSize} ${c.fontFamily}`;
      return parseFloat(c.lineHeight) - cv.measureText('CAFÉ PRÉFÉRÉ.').actualBoundingBoxAscent;
    });
    expect(gap).toBeGreaterThan(5);
  });

  test('accueil : « Comment ça marche », trois étapes aux stickers du kit et le gain du premier tampon', async ({ page }) => {
    await page.goto('/fr/');
    const how = page.locator('.how');
    await expect(how.getByRole('heading', { level: 3 })).toHaveText(['Trouve un café', 'Passe au comptoir', 'Gagne des stickers']);
    await expect(how.locator('.steps img[src^="/brand/stickers/"]')).toHaveCount(3);
    await expect(how).toContainText('woffees, les points de la maison');
    // Le chiffre vient des règles (FIRST_STAMP_WOFFEES, éprouvé dans tests/integration/gamification.test.ts), pas du texte.
    const gain = await how.locator('[data-first-stamp]').getAttribute('data-first-stamp');
    expect(Number(gain)).toBeGreaterThan(0);
    await expect(how.locator('.gain')).toContainText(`Ton premier tampon confirmé sur place rapporte ${gain}\u00a0woffees.`);
    await expect(how.getByRole('link', { name: 'Découvrir le passeport' })).toHaveAttribute('href', '/fr/passport/');
  });

  test('accueil : stockage bloqué, « Autour de moi » mène quand même à Explorer', async ({ page, context }) => {
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation({ latitude: 50.6455, longitude: 5.5734 });
    await page.addInitScript(() => Object.defineProperty(window, 'sessionStorage', { get() { throw new DOMException('The operation is insecure.', 'SecurityError'); } }));
    await page.goto('/fr/');
    await page.getByRole('link', { name: 'Autour de moi' }).click();
    await page.waitForURL('**/fr/explore/');
  });

  test('accueil : chercher « Liège » mène au guide', async ({ page }) => {
    await page.goto('/fr/');
    await page.getByRole('combobox', { name: /Chercher un café/ }).fill('liege');
    await page.keyboard.press('Enter');
    await page.waitForURL('**/fr/belgique/liege/');
    await expect(page.getByRole('heading', { level: 1 })).toContainText('Liège');
  });

  test('passeport invité : une présentation, pas un mur de connexion', async ({ page }) => {
    const res = await page.goto('/fr/passport/');
    expect(res?.status()).toBe(200);
    expect(res?.headers()['cache-control']).toBe('private, no-store'); // même adresse que le passeport d'un membre
    await expect(page).toHaveURL(/\/fr\/passport\/$/);
    await expect(page).toHaveTitle("Ton passeport café · Where's Coffee?");
    await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
    await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', /\/fr\/passport\/$/);
    // Passeport d'exemple : timbre de ville, stickers de quartier et de récompense du kit, aucun chiffre de progression.
    const sample = page.locator('[data-passport-sample]');
    await expect(sample.locator('img[src^="/brand/city-stamps/"]')).toHaveCount(1);
    await expect(sample.locator('img[src^="/brand/stickers/"]')).toHaveCount(8);
    await expect(sample).not.toContainText(/\d/);
    await expect(page.locator('.how').getByRole('heading', { level: 3 })).toHaveCount(3);
    await expect(page.locator('main .btn-cta')).toHaveText(['Créer mon passeport']);
    await expect(page.getByRole('link', { name: 'Créer mon passeport' })).toHaveAttribute('href', '/fr/connexion/?next=%2Ffr%2Fpassport%2F');
    // L'onglet Passeport reste allumé, sans bouton de retour de sous-page ; pied compact.
    await expect(page.locator('[data-tabbar] a[aria-current="page"]')).toHaveText(/Passeport/);
    await expect(page.locator('[data-tabbar][data-sub]')).toHaveCount(0);
    await expect(page.locator('.app-footer.compact')).toHaveCount(1);
    // Les écrans du passeport, eux, demandent toujours un compte.
    await page.goto('/fr/passport/journal/');
    await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fpassport%2Fjournal%2F/);
  });

  test('connexion : panneau « Bienvenue ! » et gain du passeport ; depuis l’espace propriétaire, le texte du gérant', async ({ page }) => {
    await page.goto('/fr/connexion/');
    await expect(page.locator('.welcome')).toHaveText('Bienvenue\u00a0!');
    await expect(page.locator('.lede')).toContainText(/woffees, les points de la maison\. Ton premier tampon confirmé sur place en rapporte \d+\./);
    await page.goto('/fr/proprietaire/');
    await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fproprietaire%2F/);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Espace propriétaire');
    await expect(page.locator('.lede')).toContainText('tenir ta fiche à jour');
    await expect(page.locator('.welcome')).toHaveCount(0); // pose du gérant, sans panneau
  });

  test('guide Liège : envies, liste complète, auteur en JSON-LD, un café au hasard', async ({ page }) => {
    const res = await page.goto('/fr/belgique/liege/');
    expect(res?.headers()['cache-control']).toContain('s-maxage=300');
    await expect(page.getByRole('heading', { name: 'Torréfié sur place' })).toBeVisible();
    await expect(page.getByRole('heading', { name: 'Toutes les adresses' })).toBeVisible();
    await expect(page.locator('ol.list > li')).toHaveCount(37);
    // La liste complète est la même qu'Explorer : une grille sans puces, jamais une liste numérotée brute (ses styles ont déjà été perdus une fois).
    expect(await page.locator('ol.list').evaluate((el) => { const c = getComputedStyle(el); return [c.display, c.listStyleType, c.paddingLeft]; })).toEqual(['grid', 'none', '0px']);
    // Texte alternatif des photos : une fois par café, dans la liste complète ; les rubriques au-dessus restent décoratives.
    expect(await page.locator('ol.list .media img:not(.fallback)').evaluateAll((l) => l.filter((i) => !(i as HTMLImageElement).alt).length)).toBe(0);
    expect(await page.locator('.card.rail .media img').evaluateAll((l) => l.filter((i) => (i as HTMLImageElement).alt).length)).toBe(0);
    const ld = await page.locator('script[type="application/ld+json"]').allTextContents();
    expect(ld.join()).toContain('"Article"');
    expect(ld.join()).toContain("La rédaction Where's Coffee?");
    await page.getByRole('link', { name: 'Un café au hasard' }).click();
    await expect(page).toHaveURL(/\/fr\/belgique\/liege\/[a-z0-9-]+\/$/);
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
  });

  test('guide Liège : title et sous-titre datés par la base, liens vers chaque page, prix relevés, FAQ, méthode au tutoiement', async ({ page }) => {
    await page.goto('/fr/belgique/liege/');
    await expect(page).toHaveTitle(/^Cafés et coffee shops à Liège : les 37 meilleures adresses \(\d{4}\)/);
    await expect(page.locator('.byline')).toHaveText(/^37 coffee shops et cafés de spécialité, vérifiés (en|entre) \S+ \d{4}/);
    // Chaque rubrique mène à sa page (plus seulement à une ancre), et le bloc « Selon l'envie » liste toutes les pages thématiques.
    await expect(page.locator('#brunch .band-more')).toHaveAttribute('href', '/fr/belgique/liege/cafes/brunch/');
    const themes = await page.locator('.themes a').evaluateAll((as) => as.map((a) => a.getAttribute('href')!));
    expect(themes).toContain('/fr/belgique/liege/cafes/ouvert-dimanche/');
    expect(themes).toContain('/fr/belgique/liege/cafes/gare-guillemins/');
    for (const href of themes) expect((await page.request.get(href)).status(), href).toBe(200);
    // Prix : une ligne par carte relevée, datée, avec le lien vers la source.
    const rows = page.locator('.prices tbody tr');
    expect(await rows.count()).toBeGreaterThan(0);
    await expect(rows.first().locator('td').last().locator('a')).toHaveText(/^\d\d\/\d\d\/\d{4}$/);
    await expect(rows.first().locator('td').last().locator('a')).toHaveAttribute('href', /^https:\/\//);
    await expect(page.getByRole('heading', { name: 'Combien coûte un espresso à Liège ?' })).toBeVisible();
    await expect(page.locator('.faq')).toContainText(/Horaires vérifiés pour \d+\sdes 37\scafés du guide/);
    await expect(page.getByRole('heading', { name: 'Comment on a choisi' })).toBeVisible();
    await expect(page.locator('.method')).toContainText('vérifie avant de te déplacer');
    const ld = (await page.locator('script[type="application/ld+json"]').allTextContents()).join();
    expect(ld).toContain('"datePublished":"2026-12-20T00:00:00.000Z"');
    expect(ld).toContain('"FAQPage"');
    expect(ld).not.toContain('/#brunch');
    expect(await page.locator('main').innerText()).not.toMatch(/—|vérifiez|Écrivez/);
  });

  test('fiche : pas de ligne téléphone vide, crédits photo, sources repliées, like', async ({ page }) => {
    await page.goto('/fr/belgique/liege/utamu-coffee-n-pastries/');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText("UTAMU Coffee'n Pastries");
    await expect(page.locator('.facts .row', { hasText: 'Téléphone' })).toHaveCount(0);
    await expect(page.locator('figcaption')).toHaveCount(0); // plus de crédit sous les photos
    await page.getByText('Sources et crédits').click();
    await expect(page.getByText(/Photo 1 : UTAMU/)).toBeVisible();
    await expect(page.getByText(/retirées sur simple demande/)).toBeVisible();
    await expect(page.getByRole('button', { name: /Aimer UTAMU/ }).first()).toHaveAttribute('aria-pressed', 'false');
    const ld = (await page.locator('script[type="application/ld+json"]').allTextContents()).join();
    expect(ld).toContain('CafeOrCoffeeShop');
    expect(ld).not.toMatch(/aggregateRating|servesCuisine/);
    // Chaque équipement balisé est un attribut affiché sur la fiche, avec le même libellé.
    const cafe = (await page.locator('script[type="application/ld+json"]').allTextContents()).map((t) => JSON.parse(t)).find((o) => o['@type'] === 'CafeOrCoffeeShop');
    expect(cafe.amenityFeature.length).toBeGreaterThan(0);
    for (const a of cafe.amenityFeature) await expect(page.locator('.panel .tags').getByText(a.name, { exact: true })).toBeVisible();
    await expect(page).toHaveTitle("UTAMU Coffee'n Pastries : coffee shop à Liège · Where's Coffee?");
    await expect(page.locator('meta[name="description"]')).toHaveAttribute('content', /^UTAMU Coffee'n Pastries : café de spécialité dans le quartier Hors-Château \/ Marché, Rue du Palais 2\. .{1,60}$/);
  });

  test('fiche : attributs et quartier mènent à leur page quand elle existe, pied de page vers le guide de Liège', async ({ page }) => {
    await page.goto('/fr/belgique/liege/utamu-coffee-n-pastries/');
    const tags = page.getByRole('list', { name: 'Attributs' });
    await expect(tags.getByRole('link', { name: 'Brunch' })).toHaveAttribute('href', '/fr/belgique/liege/cafes/brunch/');
    await expect(tags.getByText('Filtre')).toBeVisible();
    await expect(tags.getByRole('link', { name: 'Filtre' })).toHaveCount(0); // pas de page « filtre » : simple attribut
    for (const href of await tags.getByRole('link').evaluateAll((as) => as.map((a) => a.getAttribute('href')!))) expect((await page.request.get(href)).status(), href).toBe(200);
    await expect(page.locator('.rows .quartier-row')).toHaveAttribute('href', '/fr/belgique/liege/quartier/hors-chateau-marche/');
    expect((await page.locator('script[type="application/ld+json"]').allTextContents()).join()).toContain('https://wheres.coffee/fr/belgique/liege/quartier/hors-chateau-marche/');
    await expect(page.locator('.app-footer').getByRole('link', { name: 'Cafés à Liège' })).toHaveAttribute('href', '/fr/belgique/liege/');
  });

  test('fiche sans photo : titre, adresse et actions restent présents', async ({ page }) => {
    await page.goto('/fr/belgique/liege/mockamore/');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Mockamore');
    await expect(page.getByText('Quai des Vennes 1').first()).toBeVisible();
    await expect(page.getByRole('heading', { name: 'Les habitués' })).toBeVisible();
  });

  test.describe('fiche temporairement fermée', () => {
    test.describe.configure({ mode: 'serial' });
    test.beforeAll(() => d1("UPDATE cafes SET status='temp_closed' WHERE slug='posi-liege'"));
    test.afterAll(() => d1("UPDATE cafes SET status='published' WHERE slug='posi-liege'"));
    test('la ligne de disponibilité dit « Temporairement fermé » et quoi faire, sans second message', async ({ page }) => {
      await page.goto('/fr/belgique/liege/posi-liege/');
      const row = page.locator('[data-open-row]');
      await expect(row).toBeVisible();
      await expect(row).toHaveText(/Temporairement fermé\s+Vérifie qu’il a rouvert avant de te déplacer\./);
      await expect(row).toHaveAttribute('href', '#horaires');
      await expect(page.locator('[data-today]')).toHaveCount(0);
    });
  });

  test('page thématique : sa propre URL, en cache, liste, fait du thème, FAQ et JSON-LD sans note', async ({ page }) => {
    const res = await page.goto('/fr/belgique/liege/cafes/ouvert-dimanche/');
    expect(res?.status()).toBe(200);
    expect(res?.headers()['cache-control']).toBe('public, s-maxage=300');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Les cafés ouverts le dimanche à Liège');
    await expect(page).toHaveTitle(/^Cafés ouverts le dimanche à Liège : \d+ adresses et leurs horaires/);
    await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', 'https://wheres.coffee/fr/belgique/liege/cafes/ouvert-dimanche/');
    // Jamais sous 3 cafés ; chaque café porte ses horaires du dimanche, et la page dit sa couverture et sa date.
    const items = page.locator('ol.list > li');
    expect(await items.count()).toBeGreaterThanOrEqual(3);
    await expect(items.locator('.when')).toHaveCount(await items.count());
    await expect(items.locator('.when dt').first()).toHaveText('Dimanche');
    await expect(items.locator('.when .slot').first()).toHaveText(/^\d\d\sh\s\d\d–\d\d\sh\s\d\d$/);
    await expect(page.locator('.lede')).toHaveText(/Horaires vérifiés pour \d+\sdes \d+\scafés du guide, en \S+ \d{4}\./);
    await expect(page.getByRole('heading', { name: 'Questions fréquentes' })).toBeVisible();
    await expect(page.getByRole('link', { name: 'Les meilleurs cafés de Liège' })).toHaveAttribute('href', '/fr/belgique/liege/');
    const ld = (await page.locator('script[type="application/ld+json"]').allTextContents()).join();
    for (const type of ['"ItemList"', '"BreadcrumbList"', '"FAQPage"']) expect(ld).toContain(type);
    expect(ld).not.toContain('aggregateRating');
    expect(await page.locator('main').innerText()).not.toMatch(/—|ouvert maintenant|testé|goûté|préféré/i);
  });

  for (const [slug, h1] of [
    ['specialite', 'Où boire un bon café de spécialité à Liège'], ['brunch', 'Où bruncher à Liège'], ['terrasse', 'Les cafés avec terrasse à Liège'],
    ['matcha', 'Où boire un matcha à Liège'], ['torrefacteurs', 'Les torréfacteurs de Liège'], ['chiens-admis', 'Les cafés où ton chien est le bienvenu à Liège'],
    ['gare-guillemins', 'Un café près de la gare des Guillemins'],
  ]) test(`page thématique « ${slug} » : 200, H1, au moins 3 cafés`, async ({ page }) => {
    expect((await page.goto(`/fr/belgique/liege/cafes/${slug}/`))?.status()).toBe(200);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(h1);
    expect(await page.locator('ol.list > li').count()).toBeGreaterThanOrEqual(3);
  });

  test('gare des Guillemins : 5 cafés, du plus près au plus loin, distance à vol d’oiseau', async ({ page }) => {
    await page.goto('/fr/belgique/liege/cafes/gare-guillemins/');
    const notes = await page.locator('ol.list .note').allTextContents();
    expect(notes).toHaveLength(5);
    for (const n of notes) expect(n).toMatch(/^[\d,]+\s(m|km) de la gare des Guillemins, à vol d’oiseau$/);
    const m = notes.map((n) => parseFloat(n.replace(',', '.')) * (/\skm /.test(n) ? 1000 : 1));
    expect(m).toEqual([...m].sort((a, b) => a - b));
  });

  test('page quartier : sticker du quartier, cafés du quartier seulement, lien depuis la page ville', async ({ page }) => {
    await page.goto('/fr/belgique/liege/');
    const link = page.locator('.quartiers a', { hasText: 'Le Carré' });
    await expect(link).toHaveAttribute('href', '/fr/belgique/liege/quartier/centre-carre/');
    // Un sticker sans page (quartier sous 3 cafés) reste un décor : jamais de lien vers une 404.
    for (const href of await page.locator('.quartiers a').evaluateAll((as) => as.map((a) => a.getAttribute('href')!))) expect((await page.request.get(href)).status()).toBe(200);
    const res = await page.goto('/fr/belgique/liege/quartier/centre-carre/');
    expect(res?.headers()['cache-control']).toBe('public, s-maxage=300');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Les cafés du Carré');
    await expect(page.getByRole('img', { name: 'Sticker Le Carré' })).toBeVisible();
    expect(await page.locator('ol.list > li').count()).toBeGreaterThanOrEqual(3);
    await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', 'https://wheres.coffee/fr/belgique/liege/quartier/centre-carre/');
  });

  test('thème inconnu ou sous le seuil : 404', async ({ request }) => {
    expect((await request.get('/fr/belgique/liege/quartier/saint-leonard/')).status()).toBe(404);
    expect((await request.get('/fr/belgique/liege/cafes/cosy/')).status()).toBe(404);
    expect((await request.get('/fr/belgique/liege/cafes/')).status()).toBe(404);
    expect((await request.get('/nl/belgique/liege/cafes/brunch/')).status()).toBe(404);
  });

  test('fichier /_astro/ d’une ancienne version : 404 nu, pas le rendu de la page 404', async ({ request }) => {
    const res = await request.get('/_astro/ancien.B4sh3d.js');
    expect(res.status()).toBe(404);
    expect(await res.text()).toBe('');
  });

  test('404 pour une fiche inconnue', async ({ page }) => {
    const res = await page.goto('/fr/belgique/liege/nexiste-pas/');
    expect(res?.status()).toBe(404);
  });
});

test('boutique : une offre a un seul visuel, une remise sans espace et une seule action', async ({ page }) => {
  await page.goto('/fr/boutique/');
  const card = page.locator('.offers .pc').first();
  test.skip(await card.count() === 0, 'aucune offre dans la base locale');
  expect(await card.locator('img').count()).toBeLessThanOrEqual(1);
  expect(await card.innerText()).not.toMatch(/\d\s+%/);
  await expect(card.locator('.act, .btn')).toHaveCount(1);
  await expect(card.getByRole('link', { name: 'Me connecter' })).toBeVisible();
});

test('web : la page reste zoomable (seule l’app coupe le zoom)', async ({ page }) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('meta[name="viewport"]')).not.toHaveAttribute('content', /scalable|maximum-scale/);
});
