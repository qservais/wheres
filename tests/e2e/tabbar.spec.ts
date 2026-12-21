import { test, expect } from '@playwright/test';

// Barre « bulle qui s'étire » : l'onglet actif s'élargit avec son libellé, les autres ne montrent que l'icône.
test.describe('Barre de navigation', () => {
  test('onglet actif : classe is-active, plus large, seul libellé visible', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveCount(1);
    await expect(active).toHaveAttribute('aria-current', 'page');
    await expect(active.locator('span')).toBeVisible();
    await expect(active).toHaveText(/Explorer/);

    const inactive = nav.locator('.tab:not(.is-active)');
    await expect(inactive).toHaveCount(3);
    const wActive = (await active.boundingBox())!.width;
    for (const tab of await inactive.all()) {
      await expect(tab.locator('span')).toBeHidden();
      expect(wActive).toBeGreaterThan((await tab.boundingBox())!.width);
    }
  });

  test('« Passeport » actif tient à 360 px', async ({ page }) => {
    await page.setViewportSize({ width: 360, height: 760 });
    await page.goto('/fr/explore/'); // /passport/ demande un compte : on y pose la bulle à la main
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    await nav.locator('.tab').evaluateAll((tabs) => tabs.forEach((t) => t.classList.toggle('is-active', /Passeport/.test(t.textContent!))));
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveText(/Passeport/);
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

  test('Accueil → Explorer : la pastille suit l’onglet et garde son nom de transition', async ({ page }) => {
    await page.goto('/fr/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    await nav.getByRole('link', { name: 'Explorer' }).click();
    await expect(page).toHaveURL(/\/fr\/explore\/$/);
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveCount(1);
    await expect(active).toHaveText(/Explorer/);
    await expect(active).toHaveCSS('view-transition-name', 'tab-pill');
    // Une seule pastille nommée : un nom en double annulerait toute la transition.
    expect(await page.evaluate(() => [...document.querySelectorAll('*')].filter((el) => getComputedStyle(el).viewTransitionName === 'tab-pill').length)).toBe(1);
  });

  test('onglet actif : pastille Cobalt, texte crème ; toutes les cibles font au moins 44 px', async ({ page }) => {
    await page.goto('/fr/explore/');
    const nav = page.getByRole('navigation', { name: 'Navigation principale' });
    const active = nav.locator('.tab.is-active');
    await expect(active).toHaveCSS('background-color', 'rgb(32, 68, 184)'); // Cobalt #2044B8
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
