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

  test('Accueil → Explorer : la pastille est sous le nouvel onglet', async ({ page }) => {
    await page.goto('/fr/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    await nav.getByRole('link', { name: 'Explorer' }).click();
    await expect(page).toHaveURL(/\/fr\/explore\/$/);
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveCount(1);
    await expect(active).toHaveText(/Explorer/);
  });

  test('changer d’onglet : la pastille part au toucher sur la page quittée, la page d’arrivée continue le mouvement', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const glide = () => page.evaluate(() => document.querySelector('.dock .pill')!.getAnimations().map((a) => (a.effect as KeyframeEffect).getKeyframes().map((k) => String(k.translate))));
    // Navigation retenue : on observe la page quittée juste après le toucher.
    await page.evaluate(() => document.addEventListener('click', (e) => e.preventDefault()));
    await nav.getByRole('link', { name: 'Moi' }).click();
    const leaving = await glide();
    expect(leaving).toHaveLength(1);
    expect(leaving[0][0]).toMatch(/^calc\(0(%| \*)/);
    expect(leaving[0][1]).toMatch(/^calc\(3(00%| \*)/);
    expect(await page.evaluate(() => sessionStorage.getItem('wc:tab-from'))).toMatch(/^0\|\d{13}$/);
    // Arrivée pendant la glissade : elle continue (même trajet) ; l'heure de départ est consommée.
    await page.evaluate(() => sessionStorage.setItem('wc:tab-from', `0|${Date.now()}`));
    await page.goto('/fr/profil/');
    await expect(nav.locator('.tab.is-active')).toHaveText(/Moi/);
    expect(await page.evaluate(() => sessionStorage.getItem('wc:tab-from'))).toBeNull();
    // Arrivée après la fin (serveur lent) : la pastille est déjà en place, rien ne rejoue.
    await page.evaluate(() => sessionStorage.setItem('wc:tab-from', `0|${Date.now() - 2000}`));
    await page.goto('/fr/carte/');
    expect(await glide()).toHaveLength(0);
    await expect(nav.locator('.tab.is-active')).toHaveText(/Carte/);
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
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(/Ton carnet/);
    await expect(page.getByRole('link', { name: 'Se connecter' })).toHaveAttribute('href', /\/fr\/connexion\/\?next=/);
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
      await expect(nav.getByRole('link')).toHaveText(['Explorer', 'Carte', 'Passeport', 'Moi']);
      const active = nav.locator('[aria-current="page"]');
      await expect(active).toHaveText('Explorer');
      await expect(active).toHaveCSS('background-color', 'rgb(32, 68, 184)');
      await expect(active).toHaveCSS('color', 'rgb(245, 237, 218)');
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

  test('en-tête : Classement est une icône trophée avec un nom accessible', async ({ page }) => {
    await page.goto('/fr/');
    const link = page.getByRole('navigation', { name: 'Rubriques' }).getByRole('link', { name: 'Classement' });
    await expect(link).toHaveAttribute('href', '/fr/classement/');
    await expect(link).toHaveAttribute('title', 'Classement');
    await expect(link.locator('use')).toHaveAttribute('href', /#wc-nav-trophy$/);
    await expect(page.getByRole('navigation', { name: 'Rubriques' }).getByRole('link', { name: 'Boutique' })).toBeVisible();
  });
});
