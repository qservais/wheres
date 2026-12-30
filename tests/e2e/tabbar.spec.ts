import { test, expect } from '@playwright/test';

// Barre « bulle qui s'étire » : l'onglet actif s'élargit avec son libellé, les autres ne montrent que l'icône.
test.describe('Barre de navigation', () => {
  test('onglet actif : classe is-active, aria-current, les quatre libellés visibles', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveCount(1);
    await expect(active).toHaveAttribute('aria-current', 'page');
    await expect(active.locator('span')).toBeVisible();
    await expect(active).toHaveText(/Explorer/);

    const inactive = nav.locator('.tab:not(.is-active)');
    await expect(inactive).toHaveCount(3);
    // Kit V7 § 1 : libellés toujours lisibles, cibles ≥ 44 px.
    for (const tab of await inactive.all()) {
      await expect(tab.locator('span')).toBeVisible();
      expect((await tab.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    }
  });

  for (const [width, name] of [[320, 'Explorer'], [320, 'Passeport'], [360, 'Passeport']] as const) test(`« ${name} » actif tient à ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 760 });
    await page.goto('/fr/explore/'); // /passport/ demande un compte : on y pose la bulle à la main
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    await nav.locator('.tab').evaluateAll((tabs, n) => tabs.forEach((t) => t.classList.toggle('is-active', t.textContent!.includes(n))), name);
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveText(name);
    await page.waitForTimeout(400); // fin de l'étirement
    const label = (await active.locator('span').boundingBox())!;
    const bar = (await nav.boundingBox())!;
    expect(label.x).toBeGreaterThanOrEqual(bar.x);
    expect(label.x + label.width).toBeLessThanOrEqual(bar.x + bar.width);
    // Le libellé n'est pas rogné.
    expect(await active.locator('span').evaluate((el) => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  });

  test('le logo laisse la place au W? en descendant et revient en remontant, sans déplacer le lien', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 760 });
    await page.goto('/fr/explore/');
    const home = page.getByRole('link', { name: "Accueil Where's Coffee?" });
    const full = home.locator('.logo-full'), mark = home.locator('.logo-mark');
    await expect(mark).toHaveCSS('opacity', '0');
    const width = (await home.boundingBox())!.width;
    const scroll = async (by: number, times: number) => { for (let i = 0; i < times; i++) { await page.evaluate((y) => scrollBy(0, y), by); await page.waitForTimeout(40); } };
    await scroll(60, 6);
    await expect(mark).toHaveCSS('opacity', '1');
    await expect(full).toHaveCSS('opacity', '0');
    expect((await home.boundingBox())!.width).toBe(width);
    await scroll(-4, 1); // un tremblement ne le fait pas revenir
    await expect(mark).toHaveCSS('opacity', '1');
    await scroll(-10, 3);
    await expect(full).toHaveCSS('opacity', '1');
    await scroll(60, 3);
    await expect(mark).toHaveCSS('opacity', '1');
    await page.getByRole('navigation', { name: 'Navigation principale' }).locator('a[href="/fr/carte/"]').evaluate((a: HTMLElement) => a.click());
    await expect(page).toHaveURL(/\/carte\//);
    await expect(full).toHaveCSS('opacity', '1'); // nouvel écran : logo complet
  });

  test('lecture d’avance : le passeport, qui attribue des stickers à l’ouverture, dit qu’il ne peut pas être montré ainsi', async ({ page }) => {
    await page.goto('/fr/explore/');
    const ahead = (path: string) => page.evaluate(async (p) => (await fetch(p, { headers: { 'x-wc-ahead': '1' } })).headers.get('x-wc-live'), path);
    expect(await ahead('/fr/carte/')).toBeNull();
    expect(await ahead('/fr/passport/')).toBeNull(); // invité : rien à attribuer
  });

  test('toucher la barre repliée en grain l’ouvre d’abord, sans naviguer', async ({ page }) => {
    await page.goto('/fr/explore/');
    const dock = page.locator('[data-tabbar]');
    await page.mouse.wheel(0, 1200);
    await page.evaluate(() => scrollBy(0, 600));
    await expect(dock).toHaveClass(/is-collapsed/);
    const url = page.url();
    await page.waitForTimeout(500); // fin du repli
    const bar = (await page.locator('[data-tabbar] .tabbar').boundingBox())!;
    await page.touchscreen.tap(bar.x + bar.width / 2, bar.y + bar.height / 2);
    await expect(dock).not.toHaveClass(/is-collapsed/);
    expect(page.url()).toBe(url);
  });

  test('pilule ↔ grain : un petit geste ne replie rien, remonter rouvre ; la moitié cachée sort du clavier', async ({ page }) => {
    await page.goto('/fr/explore/');
    const dock = page.locator('[data-tabbar]'), bean = dock.locator('[data-tabbar-open]');
    const by = async (dy: number) => { await page.evaluate((d) => scrollBy({ top: d, behavior: 'instant' }), dy); await page.waitForTimeout(120); };
    for (const d of [100, 100, 100]) await by(d); // une image qui arrive au même instant n'avale qu'un geste
    await expect(dock).toHaveClass(/is-collapsed/);
    await expect(bean).toHaveAttribute('aria-expanded', 'false');
    await expect(bean).toHaveAccessibleName('Explorer. Ouvrir la navigation');
    expect(await dock.locator('.items').evaluate((el: HTMLElement) => el.inert)).toBe(true);
    for (const d of [-10, -10, -10]) await by(d); // une image qui arrive au même instant n'en avale qu'un
    await expect(dock).not.toHaveClass(/is-collapsed/);
    await expect(bean).toHaveAttribute('aria-expanded', 'true');
    for (const d of [20, -8, 20, -8]) await by(d); // va-et-vient du pouce
    await expect(dock).not.toHaveClass(/is-collapsed/);
    // Foyer clavier dans la barre : elle reste ouverte.
    await page.keyboard.press('Tab');
    await dock.getByRole('link', { name: 'Carte' }).focus();
    await by(400);
    await expect(dock).not.toHaveClass(/is-collapsed/);
  });

  test('Accueil → Explorer : la pastille est sous le nouvel onglet', async ({ page }) => {
    await page.goto('/fr/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    await nav.getByRole('link', { name: 'Explorer' }).click();
    await expect(page).toHaveURL(/\/fr\/explore\/$/);
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveCount(1);
    await expect(active).toHaveText(/Explorer/);
  });

  // Pastille sous le doigt. Safari fige la page quittée dès que la navigation part : tout ce qui se voit se joue entre le toucher et le clic,
  // puis sur la page d'arrivée, qui reprend la pastille là où elle a été laissée.
  const mid = async (l: import('@playwright/test').Locator) => { const b = (await l.boundingBox())!; return { x: b.x + b.width / 2, y: b.y + b.height / 2, w: b.width }; };

  test('toucher un onglet : la pastille file sous le doigt et grossit, avant même le clic', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const pill = nav.locator('.pill'), moi = nav.getByRole('link', { name: 'Moi' });
    const rest = (await mid(pill)).w, to = await mid(moi);
    await page.mouse.move(to.x, to.y);
    await page.mouse.down();
    await page.waitForTimeout(250);
    const held = await mid(pill);
    expect(Math.abs(held.x - to.x)).toBeLessThan(2);
    expect(held.w).toBeGreaterThan(rest + 4); // 8 % plus large sous le doigt
    await expect(moi).toHaveClass(/is-active/);
    await expect(nav.locator('.tab.is-active')).toHaveCount(1);
    await expect(nav.getByRole('link', { name: 'Explorer' })).toHaveAttribute('aria-current', 'page'); // la page n'a pas changé
    await page.mouse.up();
    await expect(page).toHaveURL(/\/fr\/profil\/$/);
  });

  test('changer d’onglet : la même pastille finit son trajet, s’étire puis se cale sous le nouvel onglet', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    await page.evaluate(() => { (window as any).__pill = document.querySelector('.dock .pill'); });
    await nav.getByRole('link', { name: 'Moi' }).click();
    await expect(page).toHaveURL(/\/fr\/profil\/$/);
    expect(await page.evaluate(() => (window as any).__pill === document.querySelector('.dock .pill'))).toBe(true);
    await expect(nav.locator('.tab.is-active')).toHaveText(/Moi/);
    await page.waitForTimeout(600);
    const pill = await mid(nav.locator('.pill')), moi = await mid(nav.getByRole('link', { name: 'Moi' }));
    expect(Math.abs(pill.x - moi.x)).toBeLessThan(2);
    expect(await nav.locator('.pill').evaluate((el) => [el.getAnimations().length, el.style.scale])).toEqual([0, '']); // calée, échelle 1
  });

  test('glisser sur la barre : la pastille suit le doigt, relâcher ouvre l’onglet survolé', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const pill = nav.locator('.pill');
    const [explorer, carte, moi] = await Promise.all(['Explorer', 'Carte', 'Moi'].map((name) => mid(nav.getByRole('link', { name }))));
    await page.mouse.move(explorer.x, explorer.y);
    await page.mouse.down();
    await page.mouse.move(moi.x, moi.y, { steps: 8 });
    await page.waitForTimeout(250);
    expect(Math.abs((await mid(pill)).x - moi.x)).toBeLessThan(2);
    await expect(nav.locator('.tab.is-active')).toHaveText(/Moi/);
    await page.mouse.move(carte.x, carte.y, { steps: 8 });
    await page.waitForTimeout(250);
    expect(Math.abs((await mid(pill)).x - carte.x)).toBeLessThan(2);
    await expect(nav.locator('.tab.is-active')).toHaveText(/Carte/);
    expect(page.url()).toMatch(/\/fr\/explore\/$/); // rien ne s'ouvre tant que le doigt est posé
    await page.mouse.up();
    await expect(page).toHaveURL(/\/fr\/carte\/$/);
  });

  test('glissé ramené sur l’onglet de la page : rien ne s’ouvre, la pastille rentre à sa taille', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const pill = nav.locator('.pill');
    const rest = await mid(pill), moi = await mid(nav.getByRole('link', { name: 'Moi' }));
    await page.mouse.move(rest.x, rest.y);
    await page.mouse.down();
    await page.mouse.move(moi.x, moi.y, { steps: 6 });
    await page.mouse.move(rest.x, rest.y, { steps: 6 });
    await page.mouse.up();
    await page.waitForTimeout(600); // fin de la pose
    expect(page.url()).toMatch(/\/fr\/explore\/$/);
    await expect(nav.locator('.tab.is-active')).toHaveText(/Explorer/);
    await expect.poll(async () => { const back = await mid(pill); return Math.max(Math.abs(back.x - rest.x), Math.abs(back.w - rest.w)); }).toBeLessThan(1);
  });

  test('mouvement réduit : pas de suivi, la pastille est posée d’un coup sous l’onglet touché', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    await page.evaluate(() => document.addEventListener('click', (e) => e.preventDefault())); // navigation retenue : on observe la page quittée
    await nav.getByRole('link', { name: 'Moi' }).click();
    const pill = nav.locator('.pill'), moi = await mid(nav.getByRole('link', { name: 'Moi' }));
    expect(Math.abs((await mid(pill)).x - moi.x)).toBeLessThan(1);
    expect(await pill.evaluate((el) => el.getAnimations().length)).toBe(0);
    await expect(nav.locator('.tab.is-active')).toHaveText(/Moi/);
  });

  test('onglet actif : pastille Cobalt, texte crème ; toutes les cibles font au moins 44 px', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const active = nav.locator('.tab.is-active');
    await expect(nav.locator('.pill')).toHaveCSS('background-color', 'rgb(32, 68, 184)'); // Cobalt #2044B8, pastille sous l'actif
    await expect(active).toHaveCSS('color', 'rgb(245, 237, 218)'); // Crème #F5EDDA
    for (const tab of await nav.locator('.tab').all()) {
      const box = (await tab.boundingBox())!;
      expect(box.width).toBeGreaterThanOrEqual(44);
      expect(box.height).toBeGreaterThanOrEqual(44);
    }
  });

  test('pied de page : le dernier lien reste au-dessus de la barre flottante', async ({ page }) => {
    for (const path of ['/fr/', '/fr/belgique/liege/']) {
      await page.goto(path);
      const footer = page.locator('footer.app-footer');
      await expect(footer.getByRole('link', { name: 'Confidentialité' })).toHaveAttribute('href', '/fr/confidentialite/');
      await page.evaluate(() => scrollTo(0, document.documentElement.scrollHeight));
      await page.waitForTimeout(500); // fin du repli de la barre
      const last = (await footer.locator('a').last().boundingBox())!;
      const bar = (await page.locator('[data-tabbar] .tabbar').boundingBox())!;
      expect(last.y + last.height).toBeLessThanOrEqual(bar.y);
    }
  });

  test('profil invité : proposition de connexion, sans chiffres', async ({ page }) => {
    await page.goto('/fr/profil/');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(/Ton passeport/);
    await expect(page.getByRole('link', { name: 'Me connecter' })).toHaveAttribute('href', /\/fr\/connexion\/\?next=/);
    await expect(page.locator('.figures')).toHaveCount(0);
  });

  test('une seule navigation principale accessible à chaque largeur ; desktop : en-tête à libellés, aucune barre en bas', async ({ page }) => {
    for (const [width, desktop] of [[320, false], [390, false], [768, false], [1024, true], [1440, true], [1920, true]] as const) {
      await page.setViewportSize({ width, height: 900 });
      await page.goto('/fr/explore/');
      const nav = page.getByRole('navigation', { name: 'Navigation principale' });
      await expect(nav).toHaveCount(1); // l'autre est en display:none, hors de l'arbre d'accessibilité
      await expect(page.locator('[data-tabbar]')).toBeVisible({ visible: !desktop });
      await expect(page.locator('header .main-nav')).toBeVisible({ visible: desktop });
      if (!desktop) continue;
      await expect(nav.getByRole('link')).toHaveText(['Accueil', 'Explorer', 'Carte', 'Passeport', 'Boutique']);
      const active = nav.locator('[aria-current="page"]');
      await expect(active).toHaveText('Explorer');
      // Soulignée au trait Tomate, comme sur la maquette : la rubrique ouverte ne tient pas qu'à la graisse du texte.
      expect(await active.evaluate((el) => { const c = getComputedStyle(el, '::after'); return [c.backgroundColor, c.scale]; })).toEqual(['rgb(236, 76, 47)', '1']);
      await expect(page.locator('.site-header').getByRole('link', { name: 'Moi' })).toBeVisible();
      for (const link of await page.locator('.site-header a:visible').all()) expect((await link.boundingBox())!.height).toBeGreaterThanOrEqual(44);
      // En-tête aligné sur le conteneur des pages.
      const hdr = (await page.locator('header .hdr').boundingBox())!;
      const wrap = (await page.locator('footer.app-footer .wrap').boundingBox())!;
      expect(Math.abs(hdr.x - wrap.x)).toBeLessThanOrEqual(1);
      expect(Math.abs(hdr.width - wrap.width)).toBeLessThanOrEqual(1);
    }
  });

  test('desktop : pied de page atteignable jusqu’au dernier lien, sans barre par-dessus', async ({ page }) => {
    await page.setViewportSize({ width: 1280, height: 800 });
    for (const path of ['/fr/', '/fr/classement/', '/fr/profil/', '/fr/confidentialite/']) {
      await page.goto(path, { waitUntil: 'domcontentloaded' });
      await page.evaluate(() => scrollTo(0, document.documentElement.scrollHeight));
      const last = page.locator('footer.app-footer a').last();
      await expect(last).toBeInViewport();
      const box = (await last.boundingBox())!;
      expect(await page.evaluate(([x, y]) => document.elementFromPoint(x, y)?.closest('footer') !== null, [box.x + box.width / 2, box.y + box.height / 2])).toBe(true);
    }
  });

  test('onglet Carte : pointe vers /fr/carte/', async ({ page }) => {
    await page.goto('/fr/explore/');
    await expect(page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link', { name: 'Carte' })).toHaveAttribute('href', '/fr/carte/');
  });

  test('en-tête : le trophée du classement attend trois participants, puis porte un nom accessible', async ({ page }) => {
    await page.goto('/fr/classement/');
    const ranked = await page.locator('ol.podium li, ol.rows li').count();
    await page.goto('/fr/explore/'); // l'Accueil a sa propre tête au téléphone
    const link = page.getByRole('navigation', { name: 'Rubriques' }).getByRole('link', { name: 'Classement' });
    await expect(page.getByRole('contentinfo').getByRole('link', { name: /classement/i })).toBeVisible(); // toujours au pied de page
    if (ranked < 3) return expect(link).toHaveCount(0);
    await expect(link).toHaveAttribute('href', '/fr/classement/');
    await expect(link).toHaveAttribute('title', 'Classement');
    await expect(link.locator('use')).toHaveAttribute('href', /#wc-nav-trophy$/);
    await expect(page.getByRole('navigation', { name: 'Rubriques' }).getByRole('link', { name: 'Boutique' })).toBeVisible();
  });
});
