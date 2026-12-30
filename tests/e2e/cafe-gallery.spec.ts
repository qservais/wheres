import { SCANNER } from '../../src/lib/features';
import { test, expect } from '@playwright/test';

// Kit V8 § 1 : galerie interactive + visionneuse accessible ; scanner absent sur ordinateur ; retour des sous-pages dans la barre.
const MANY = '/fr/belgique/liege/constantin-cafe-cathedrale/'; // plusieurs photos

test('galerie : chevrons et n/N, visionneuse au clic (flèches, vignettes, Échap, focus rendu)', async ({ page }) => {
  await page.goto(MANY);
  const g = page.locator('[data-gallery]');
  const n = await g.locator('[data-open]').count();
  test.skip(n < 2, 'moins de 2 photos en local');
  await expect(g.locator('[data-count]')).toHaveText(`1/${n}`);
  // Au doigt on balaie (pas de chevrons) ; à la souris, le chevron fait le même déplacement.
  const next = g.getByRole('button', { name: 'Photo suivante' });
  if (await next.isVisible()) await next.click();
  else await g.locator('[data-slides]').evaluate((el) => el.scrollTo({ left: (el.children[1] as HTMLElement).offsetLeft, behavior: 'instant' }));
  await expect(g.locator('[data-count]')).toHaveText(`2/${n}`);
  const opener = g.locator('[data-open="0"]');
  await opener.click();
  const lb = page.locator('[data-lightbox]');
  await expect(lb).toBeVisible();
  await expect(lb.locator('[data-lb-count]')).toHaveText(`1/${n}`);
  await page.keyboard.press('ArrowRight');
  await expect(lb.locator('[data-lb-count]')).toHaveText(`2/${n}`);
  await page.keyboard.press('ArrowLeft');
  await lb.getByRole('button', { name: `Photo ${n}` }).click();
  await expect(lb.locator('[data-lb-count]')).toHaveText(`${n}/${n}`);
  await page.keyboard.press('Escape');
  await expect(lb).toBeHidden();
  await expect(g.locator(`[data-open="${n - 1}"]`)).toBeFocused();
});

test('galerie : le premier média réserve sa place, pas de scroll horizontal de page', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 });
  await page.goto(MANY);
  // Hauteur fixée par la feuille de style (photo bord à bord), pas par l'image : rien ne bouge quand elle arrive.
  await page.route(/\/media\//, (r) => r.abort());
  await page.reload();
  expect((await page.locator('[data-photo] img').first().boundingBox())!.height).toBeGreaterThanOrEqual(180);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
});

test('visionneuse : l’aplat monte à l’ouverture et redescend avant la fermeture ; net en mouvement réduit', async ({ page }) => {
  await page.goto(MANY);
  const lb = page.locator('[data-lightbox]');
  // Synchrone, donc insensible à la charge : état de la boîte de dialogue juste après le geste.
  const after = (act: 'open' | 'close') => page.evaluate((act) => {
    const d = document.querySelector<HTMLDialogElement>('dialog[data-lightbox]')!;
    (act === 'open' ? document.querySelector<HTMLElement>('[data-open="0"]')! : d.querySelector<HTMLElement>('[data-lb-close]')!).click();
    return { open: d.open, anims: d.getAnimations().map((a) => (a as CSSAnimation).animationName ?? 'sortie') };
  }, act);
  expect(await after('open')).toEqual({ open: true, anims: ['unveil-up'] });
  await expect(lb).toHaveCSS('clip-path', 'none'); // arrivée : plus aucun masque
  expect(await after('close')).toEqual({ open: true, anims: ['sortie'] }); // encore ouverte : elle redescend d'abord
  await expect(lb).toBeHidden();
  await expect(page.locator('[data-open="0"]')).toBeFocused();
  await page.emulateMedia({ reducedMotion: 'reduce' });
  expect(await after('open')).toEqual({ open: true, anims: [] });
  expect(await after('close')).toEqual({ open: false, anims: [] });
});

test('photo : elle monte par un masque net, jamais en fondu, sans rien décaler ; venue du cache, aucun mouvement', async ({ page }) => {
  // Relevé à chaque image, dès le début du document : masque, opacité et boîte de la première photo.
  await page.addInitScript(() => {
    const rows: string[][] = ((window as any).__ph = []);
    const tick = () => {
      const el = document.querySelector<HTMLImageElement>('[data-photo] img');
      if (el) { const s = getComputedStyle(el), r = el.getBoundingClientRect(); rows.push([el.dataset.ld ?? '', s.clipPath, s.opacity, [r.x, r.y, r.width, r.height].map(Math.round).join()]); }
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  });
  const rows = () => page.evaluate(() => (window as any).__ph as string[][]);
  const first = page.locator('[data-photo] img').first();
  // Réseau lent (l'interception coupe aussi le cache HTTP) : la photo arrive après le premier rendu.
  await page.route('**/media/**', async (route) => { await new Promise((r) => setTimeout(r, 300)); await route.continue(); });
  await page.goto(MANY);
  await expect(first).toHaveAttribute('data-ld', '1');
  await expect(first).toHaveCSS('clip-path', 'inset(0px)');
  expect(await first.evaluate((i) => getComputedStyle(i).transitionProperty)).toContain('clip-path');
  const slow = await rows();
  expect(slow[0].slice(0, 2)).toEqual(['', 'inset(calc(100% - 1px) 0px 0px)']); // cachée par le masque avant d'arriver, à 1px près (sinon Chrome ne la charge jamais)
  expect(new Set(slow.map((r) => r[2]))).toEqual(new Set(['1'])); // jamais de fondu
  expect(new Set(slow.map((r) => r[3])).size).toBe(1); // la boîte ne bouge pas
  // Deuxième passage, photo en cache : aucun masque, aucun mouvement.
  await page.unroute('**/media/**');
  // Sous charge, une lecture du cache peut dépasser le seuil de 40 ms du script d'en-tête : on repasse jusqu'à la voir classée « en cache ».
  await expect(async () => { await page.goto(MANY); await expect(first).toHaveAttribute('data-ld', '0', { timeout: 5000 }); }).toPass();
  expect(new Set((await rows()).filter((r) => r[0]).map((r) => r[1]))).toEqual(new Set(['none']));
});

test('écran « ville complète » : l’aplat monte (aucun fondu) et redescend à la fermeture', async ({ page }) => {
  await page.goto('/fr/dev/stickers/');
  const done = page.locator('[data-city-complete]');
  expect(await done.evaluate((el: HTMLElement) => { el.hidden = false; const s = getComputedStyle(el); return [s.animationName, s.opacity]; })).toEqual(['unveil-up', '1']);
  expect(await done.evaluate((el) => { el.querySelector<HTMLElement>('[data-close]')!.click(); return [el.isConnected, el.getAnimations().length]; })).toEqual([true, 2]); // encore là : arrivée en cours + sortie
  await expect(done).toHaveCount(0);
});

test('adresses : « Adresse sélectionnée », cartes de même hauteur', async ({ page }) => {
  await page.goto(MANY);
  await expect(page.getByText('Tu es ici')).toHaveCount(0);
  await expect(page.locator('.addr-card[aria-current="page"]')).toContainText('Adresse sélectionnée');
  const hs = await page.locator('.addr-card').evaluateAll((els) => els.map((e) => e.getBoundingClientRect().height));
  expect(new Set(hs.map(Math.round)).size).toBe(1);
});

test('rédaction : « Tu tiens cet établissement ? »', async ({ page }) => {
  await page.goto(MANY);
  await expect(page.getByText(/Tu tiens cet établissement/)).toBeVisible();
});

test.describe('connecté', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.beforeEach(async ({ context, baseURL }) => {
    await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  });

  test('scanner : visible sur mobile tactile, masqué sur ordinateur (souris)', async ({ page, browser }) => {
    await page.goto('/fr/passport/journal/');
    await expect(page.locator('header [data-scan-open]')).toHaveCount(SCANNER ? 1 : 0);
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 900 }, isMobile: false, hasTouch: false }); // pointeur fin, survol
    await ctx.addCookies(await page.context().cookies());
    const desk = await ctx.newPage();
    await desk.goto(new URL('/fr/passport/journal/', page.url()).href);
    await expect(desk.locator('[data-scan-open]:visible')).toHaveCount(0);
    // Le deep-link QR ouvre toujours la feuille de visite, sans scanner.
    await desk.goto(new URL(`${MANY}?scan=1`, page.url()).href);
    await expect(desk.locator('.sheet:popover-open')).toBeVisible();
    await ctx.close();
  });

  test('en-tête : « À visiter » à un toucher, cible de 44 px, rien ne déborde à 320 px', async ({ page }) => {
    await page.setViewportSize({ width: 320, height: 640 });
    await page.goto('/fr/explore/');
    const saved = page.locator('header').getByRole('link', { name: 'À visiter' }), box = (await saved.boundingBox())!;
    expect(Math.min(box.width, box.height)).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await saved.click();
    await expect(page.getByRole('heading', { level: 1, name: 'À visiter' })).toBeVisible();
    await expect(saved).toHaveAttribute('aria-current', 'page');
  });

  test('en-tête : une seule entrée Boutique, le solde', async ({ page }) => {
    await page.goto('/fr/explore/');
    await expect(page.locator('header a[href="/fr/boutique/"]').filter({ visible: true })).toHaveCount(1); // la rubrique en texte n'est que sur ordinateur
    await expect(page.locator('header [data-woffee-slot] a')).toHaveAttribute('href', '/fr/boutique/');
  });

  test('sous-page : retour à gauche dans la barre du bas + navigation ; repli vers la page parente', async ({ page }) => {
    await page.goto('/fr/passport/journal/');
    const back = page.locator('.dock [data-context-back]');
    await expect(back).toHaveAttribute('href', '/fr/passport/');
    await expect(page.locator('.dock nav ul .tab')).toHaveCount(4);
    await page.goto('/fr/passport/');
    await page.goto('/fr/passport/journal/');
    await page.locator('.dock [data-context-back]').click();
    await expect(page).toHaveURL(/\/fr\/passport\/$/);
  });
});
