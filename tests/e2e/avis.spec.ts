import { expect, test, type Page } from '@playwright/test';

// « Donner mon avis » en deux étapes : toucher ce qu'on a aimé, puis écrire. L'envoi est simulé : rien n'est publié.
const COOKIE = process.env.PASSPORT_COOKIE;
test.skip(!COOKIE, 'PASSPORT_COOKIE absent');
const CAFE = '/fr/belgique/liege/utamu-coffee-n-pastries/'; // menu complet : tout y est proposé
const cookie = { name: '__Secure-better-auth.session_token', value: COOKIE!, domain: 'localhost', path: '/', secure: true, httpOnly: true, sameSite: 'Lax' as const };
const open = async (page: Page, cafe = CAFE) => {
  await page.context().addCookies([cookie]);
  await page.goto(cafe);
  await page.locator('.give-btn').click();
  const sheet = page.locator('#avis-feuille');
  await expect(sheet).toBeVisible();
  return sheet;
};

test('pastilles, puis texte avec ses choix sous les yeux ; retour sans rien perdre ; envoi des deux', async ({ page }) => {
  let sent = '';
  await page.route('**/api/reviews/', (r) => { sent = r.request().postData() ?? ''; return r.fulfill({ json: { woffees: 15 } }); });
  const sheet = await open(page), text = sheet.getByLabel('Un mot pour les suivants');
  await expect(sheet.locator('input:checked')).toHaveCount(0); // rien de présélectionné
  await expect(text).toBeHidden();
  const tall = await sheet.evaluate((e: HTMLElement) => e.offsetHeight);
  await sheet.getByRole('checkbox', { name: 'Bon espresso' }).check();
  await sheet.getByRole('checkbox', { name: 'Belle ambiance' }).check();
  expect(await sheet.evaluate((e: HTMLElement) => e.offsetHeight)).toBe(tall); // cocher ne fait pas sauter la feuille
  await sheet.getByRole('button', { name: 'Continuer' }).click();
  await expect(sheet.locator('[data-picked] li')).toHaveText(['Bon espresso', 'Belle ambiance']);
  await text.fill('Prends l’espresso au comptoir.');
  await sheet.getByRole('button', { name: 'Retour' }).click();
  await expect(sheet.locator('input:checked')).toHaveCount(2);
  await sheet.getByRole('button', { name: 'Continuer' }).click();
  await expect(text).toHaveValue('Prends l’espresso au comptoir.');
  expect(sent).toBe('');
  await sheet.getByRole('button', { name: 'Publier mon avis' }).click();
  await expect(sheet).toContainText('Avis publié. Merci !');
  for (const part of ['espresso', 'ambiance', 'au comptoir']) expect(sent).toContain(part);
});

test('Entrée sur une pastille passe à la suite, la croix ferme, rien ne déborde', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  const sheet = await open(page);
  for (const width of [320, 390]) {
    await page.setViewportSize({ width, height: 844 });
    expect(await sheet.evaluate((e) => e.scrollWidth - e.clientWidth), `@${width}`).toBeLessThanOrEqual(0);
  }
  for (const b of await sheet.locator('.chips label').all()) expect((await b.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await sheet.locator('.chips input').first().focus();
  await page.keyboard.press('Enter');
  await expect(sheet.getByLabel('Un mot pour les suivants')).toBeVisible();
  await sheet.getByRole('button', { name: 'Fermer' }).click();
  await expect(sheet).toBeHidden();
});

test('sans JavaScript : les deux étapes se suivent, un seul bouton pour publier', async ({ browser, baseURL }) => {
  const page = await (await browser.newContext({ javaScriptEnabled: false, baseURL })).newPage();
  const sheet = await open(page);
  await expect(sheet.getByText('Bon espresso')).toBeVisible();
  await expect(sheet.getByLabel('Un mot pour les suivants')).toBeVisible();
  await expect(sheet.locator('button[type=submit]:visible')).toHaveCount(1);
  await page.context().close();
});

test('à boire et à manger : seulement ce que le café sert ; rien de connu : directement le texte', async ({ page }) => {
  let sheet = await open(page, '/fr/belgique/liege/get-your-mug-carmes/');
  await expect(sheet.getByRole('checkbox', { name: 'Bon matcha' })).toBeAttached();
  await expect(sheet.getByRole('checkbox', { name: 'Bon filtre' })).toHaveCount(0);

  let sent = '';
  await page.route('**/api/reviews/', (r) => { sent = r.request().postData() ?? ''; return r.fulfill({ json: { woffees: 15 } }); });
  sheet = await open(page, '/fr/belgique/liege/8grams-store/'); // ni menu relevé, ni attribut de ce genre
  await expect(sheet.locator('input[type=checkbox]')).toHaveCount(0);
  await expect(sheet.getByRole('button', { name: /Continuer|Retour/ })).toHaveCount(0);
  await sheet.getByLabel('Un mot pour les suivants').fill('Un vrai espresso italien.');
  await sheet.getByRole('button', { name: 'Publier mon avis' }).click();
  await expect(sheet).toContainText('Avis publié. Merci !');
  expect(sent).toContain('espresso italien');
});

test('« Continuer » : les deux étapes glissent bord à bord, la feuille n’est jamais vide, puis rien ne reste derrière', async ({ page }) => {
  const sheet = await open(page);
  for (const [button, sign] of [['[data-review-next]', 1], ['[data-review-prev]', -1]] as const) {
    const mid = await sheet.evaluate((el, b) => {
      const parts = () => [...el.querySelectorAll('form > :is(.s1, .s2)')].map((p) => p.getBoundingClientRect());
      const title = () => el.querySelector('h2')!.getBoundingClientRect().top - el.getBoundingClientRect().top;
      el.scrollTop = 0;
      const before = title();
      el.querySelector<HTMLElement>(b)!.click();
      const all = el.getAnimations({ subtree: true }).filter((a) => !(a instanceof CSSTransition));
      for (const a of all) { a.pause(); a.currentTime = 80; }
      const [one, two] = parts(), jump = title() - before;
      for (const a of all) a.play();
      return { jump, gap: two.left - one.left, width: el.clientWidth, x: one.left, shown: one.height > 0 && two.height > 0 };
    }, button);
    expect(mid.shown).toBe(true);
    expect(mid.jump).toBeCloseTo(0, 0); // le titre reste en place
    expect(mid.x).toBeLessThan(0);
    expect(mid.gap).toBeCloseTo(mid.width, 0);
    await expect(sheet.locator(sign > 0 ? 'form > .s1' : 'form > .s2')).toBeHidden();
    await expect(sheet.locator('[inert]')).toHaveCount(0);
    expect(await sheet.evaluate((e) => e.scrollWidth - e.clientWidth)).toBeLessThanOrEqual(0);
  }
});
