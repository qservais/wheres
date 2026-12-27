import { test, expect, type Page } from '@playwright/test';

const FICHE = '/fr/belgique/liege/the-cap-liege/';
const menu = (page: Page) => page.locator('.go-there-menu').first();
const open = async (page: Page) => {
  await page.getByRole('button', { name: /Y aller/ }).first().click();
  await expect(menu(page)).toBeVisible();
};

test('fiche : les 4 apps, en nouvel onglet avec noopener', async ({ page }) => {
  await page.goto(FICHE);
  await open(page);
  await expect(menu(page).locator('.grab')).toBeVisible(); // la poignée annonce le geste
  const links = menu(page).getByRole('link');
  await expect(links).toHaveText(['Google Maps', 'Plans', 'Waze', 'Citymapper']);
  for (const a of await links.all()) {
    await expect(a).toHaveAttribute('target', '_blank');
    await expect(a).toHaveAttribute('rel', /noopener/);
  }
});

test('fiche : Échap, toucher extérieur et retour arrière ferment le menu', async ({ page }) => {
  await page.goto(FICHE);
  await open(page);
  await page.keyboard.press('Escape');
  await expect(menu(page)).toBeHidden();
  expect(page.url()).toContain(FICHE);

  await open(page);
  await page.mouse.click(195, 40); // au-dessus de la feuille du bas
  await expect(menu(page)).toBeHidden();
  expect(page.url()).toContain(FICHE);

  await open(page);
  await page.goBack();
  await expect(menu(page)).toBeHidden();
  expect(page.url()).toContain(FICHE); // le retour ferme le menu sans quitter la fiche
});


test('fiche : une feuille du site (posée en bas, sans arrondi, filets de 1 px), « Fermer » la referme et rend le focus', async ({ page }) => {
  await page.goto(FICHE);
  await open(page);
  const m = menu(page);
  await expect(m).toHaveClass(/\bsheet\b/);
  expect(await m.evaluate((el) => getComputedStyle(el).transitionProperty)).toContain('translate'); // montée et sortie de [popover].sheet
  await expect.poll(() => m.evaluate((el) => Math.round(innerHeight - el.getBoundingClientRect().bottom))).toBe(0);
  for (const el of [m, m.getByRole('link').first()]) {
    await expect(el).toHaveCSS('border-radius', '0px');
    await expect(el).toHaveCSS('border-top-width', '1px');
  }
  // « Fermer » est une commande du kit (issue 208) : pilule, à sa largeur, même au fond de la rangée .act-duo de la fiche.
  const shut = m.getByRole('button', { name: 'Fermer' });
  await expect(shut).toHaveClass(/\bact\b/);
  await expect(shut).toHaveCSS('border-radius', '999px');
  expect((await shut.boundingBox())!.height).toBeGreaterThanOrEqual(52);
  expect((await shut.boundingBox())!.width).toBeLessThan((await m.boundingBox())!.width / 2);
  await m.getByRole('button', { name: 'Fermer' }).click();
  await expect(m).toBeHidden();
  await expect(page.getByRole('button', { name: /Y aller/ }).first()).toBeFocused();
});

test('sans la propriété overlay (WebKit) : une copie de la feuille redescend puis s’en va ; rien en mouvement réduit', async ({ page }) => {
  await page.addInitScript(() => {
    const supports = CSS.supports.bind(CSS);
    CSS.supports = ((...a: [string]) => a[0] !== 'overlay: auto' && supports(...a)) as typeof CSS.supports;
    const seen: string[] = ((window as any).__ghosts = []);
    new MutationObserver((ms) => ms.forEach((m) => {
      m.addedNodes.forEach((n) => (n as Element).classList?.contains('leaving') && seen.push('posée'));
      m.removedNodes.forEach((n) => (n as Element).classList?.contains('leaving') && seen.push('retirée'));
    })).observe(document, { childList: true, subtree: true });
  });
  const ghosts = () => page.evaluate(() => (window as any).__ghosts as string[]);
  await page.goto(FICHE);
  await open(page);
  await page.keyboard.press('Escape');
  await expect.poll(ghosts).toEqual(['posée', 'retirée']);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await open(page);
  await page.keyboard.press('Escape');
  await expect(menu(page)).toBeHidden();
  expect(await ghosts()).toEqual(['posée', 'retirée']);
});

// Glissé au doigt (src/scripts/sheet-exit.ts) : des événements tactiles fabriqués, Playwright n'a pas de glissé tactile.
const drag = (page: Page, dy: number, end = true) => page.evaluate(async ({ dy, end }) => {
  const el = document.querySelector('.go-there-menu:popover-open')!, r = el.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + 12;
  const fire = (type: string, at: number) => { // un Event habillé : WebKit refuse `new Touch()`
    const e = new Event(type, { bubbles: true, cancelable: true });
    Object.defineProperty(e, 'touches', { value: type === 'touchend' ? [] : [{ clientX: x, clientY: at }] });
    el.dispatchEvent(e);
  };
  fire('touchstart', y);
  for (let i = 1; i <= 5; i++) { fire('touchmove', y + (dy * i) / 5); await new Promise((ok) => setTimeout(ok, 60)); }
  const moved = Math.round(el.getBoundingClientRect().top - r.top);
  if (end) fire('touchend', y + dy);
  return moved;
}, { dy, end });
const gap = (page: Page) => menu(page).evaluate((el) => Math.round(innerHeight - el.getBoundingClientRect().bottom));

test('fiche : glisser la feuille vers le bas la ferme ; un petit glissé la laisse revenir, vers le haut elle ne bouge pas', async ({ page }) => {
  await page.goto(FICHE);
  await open(page);
  await expect.poll(() => gap(page)).toBe(0);

  expect(await drag(page, -60)).toBe(0); // vers le haut : rien
  expect(await drag(page, 30)).toBe(30); // elle suit le doigt
  await expect(menu(page)).toBeVisible();
  await expect.poll(() => gap(page)).toBe(0); // lâchée trop tôt : elle se repose

  expect(await drag(page, 200)).toBe(200);
  await expect(menu(page)).toBeHidden();
  expect(page.url()).toContain(FICHE);

  await open(page); // rouverte : posée en bas, rien ne reste du glissé
  await expect.poll(() => gap(page)).toBe(0);
  expect(await menu(page).getAttribute('style')).toBeFalsy();
});
