import { test, expect, type APIRequestContext } from '@playwright/test';

// « Qu'as-tu pris ? » : pastilles du ticket de tampon et du journal. Session locale dans PASSPORT_COOKIE.
// Le test consigne une visite déclarée datée du 1er janvier 2001 (hors de toute série, quête ou année en cours) et la supprime à la fin.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
test.describe.configure({ mode: 'serial' });

const FICHE = '/fr/belgique/liege/8grams-store/';
const JOURNAL = '/fr/passport/journal/?n=600'; // le passage de 2001 est le plus ancien : toutes les tranches
const session = (baseURL: string) => ({ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' as const });
let visitId = '', ticket = '';

test.beforeEach(async ({ context, baseURL }) => { await context.addCookies([session(baseURL!)]); });

/** Visite déclarée du 1er janvier 2001 dans le café de la fiche : son identifiant et l'adresse de son ticket. */
async function declare(request: APIRequestContext, cafeId: string) {
  const res = await request.post('/api/visits/', { multipart: { cafeId, visitedOn: '2001-01-01' }, headers: { accept: 'application/json' } });
  const r = await res.json() as { visit: { id: string }; ticket: { status: string; from: number; to: number } };
  return { id: r.visit.id, url: `${FICHE}?visite=${r.ticket.status}&ticket=${r.ticket.from}-${r.ticket.to}-${r.visit.id}` };
}

test('ticket : une rangée de pastilles à une touche, enregistrée sur place, effacée en la retouchant', async ({ page }) => {
  await page.goto(FICHE);
  ({ id: visitId, url: ticket } = await declare(page.request, await page.locator('input[name=cafeId]').first().inputValue()));
  await page.goto(`${ticket}#ticket`);
  await page.evaluate(() => { (window as any).__same = true; });
  const pick = page.locator('[data-ticket] form[data-drink]');
  await expect(pick.getByRole('group', { name: /Qu’as-tu pris/ })).toBeVisible();
  const pills = pick.getByRole('button');
  await expect(pills).toHaveText(['Espresso', 'Café filtre', 'Cappuccino', 'Flat white', 'Latte', 'Matcha', 'Chai', 'Thé', 'Autre']);
  for (const b of await pills.all()) expect((await b.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await expect(pick.locator('[aria-pressed="true"]')).toHaveCount(0); // facultatif : rien n'est choisi d'avance
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);

  await pick.getByRole('button', { name: 'Flat white' }).click();
  await expect(pick.getByRole('button', { name: 'Flat white' })).toHaveAttribute('aria-pressed', 'true');
  await expect(pick.getByRole('status')).toHaveText('Noté.');
  expect(await page.evaluate(() => (window as any).__same)).toBe(true); // sans rechargement
  await expect(page.locator('[data-ticket]')).toBeVisible(); // le ticket reste posé

  await page.reload(); // la boisson est sur la visite
  await expect(pick.locator('[aria-pressed="true"]')).toHaveText('Flat white');
  await pick.getByRole('button', { name: 'Latte' }).click();
  await expect(pick.locator('[aria-pressed="true"]')).toHaveText('Latte');
  await pick.getByRole('button', { name: 'Latte' }).click();
  await expect(pick.locator('[aria-pressed="true"]')).toHaveCount(0);
  await expect(pick.getByRole('status')).toHaveText('Effacé.');
});

test('sans JS : chaque pastille est un bouton d’envoi, le serveur ramène au ticket avec la boisson cochée', async ({ browser, baseURL }) => {
  test.skip(!visitId, 'visite de test absente');
  const ctx = await browser.newContext({ javaScriptEnabled: false, baseURL, viewport: { width: 390, height: 844 } });
  await ctx.addCookies([session(baseURL!)]);
  const page = await ctx.newPage();
  await page.goto(`${ticket}#ticket`);
  const pick = page.locator('[data-ticket] form[data-drink]');
  await pick.getByRole('button', { name: 'Chai' }).click();
  await expect(page).toHaveURL(new RegExp(`ticket=\\d+-\\d+-${visitId}#ticket$`));
  await expect(pick.locator('[aria-pressed="true"]')).toHaveText('Chai');
  await expect(pick.locator('[data-drink-status]')).toHaveText(''); // la pastille cochée suffit, pas de mode d'emploi
  await ctx.close();
});

test('journal : la boisson du passage se lit, se modifie et s’efface', async ({ page }) => {
  test.skip(!visitId, 'visite de test absente');
  await page.goto(JOURNAL);
  const summary = page.locator(`#v-${visitId} .v-drink`), row = page.locator('#edition');
  await expect(summary).toContainText('Chai');
  expect((await summary.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await summary.click();
  await expect(row.locator('[aria-pressed="true"]')).toHaveText('Chai');
  await row.getByRole('button', { name: 'Matcha' }).click();
  await expect(summary).toContainText('Matcha');
  await row.getByRole('button', { name: 'Matcha' }).click();
  await expect(summary).toContainText('Ajouter une boisson');
  await page.reload();
  await expect(summary).toContainText('Ajouter une boisson');
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
});

test('journal : corriger la date d’un passage noté, date future refusée sans rien changer, puis le supprimer', async ({ page }) => {
  test.skip(!visitId, 'visite de test absente');
  await page.goto(JOURNAL);
  const row = page.locator(`#v-${visitId}`), sheet = page.locator('#edition');
  const edit = async (day: string) => {
    await row.getByRole('link', { name: /^Modifier ou supprimer/ }).click();
    const input = sheet.getByLabel('Date du passage');
    await input.evaluate((el: HTMLInputElement, d) => { el.removeAttribute('max'); el.value = d; }, day);
    expect(await sheet.evaluate((li) => li.scrollWidth - li.clientWidth)).toBeLessThanOrEqual(0);
    await sheet.getByRole('button', { name: 'Enregistrer' }).click();
  };
  await edit('2001-01-03');
  await expect(row.locator('time').first()).toHaveAttribute('datetime', '2001-01-03');
  await edit('2999-01-01');
  await expect(page.getByRole('alert')).toContainText('Date pas changée');
  await expect(row.locator('time').first()).toHaveAttribute('datetime', '2001-01-03');
  await row.getByRole('link', { name: /^Modifier ou supprimer/ }).click();
  await sheet.getByText('Supprimer ce passage').click();
  await sheet.getByRole('button', { name: 'Supprimer', exact: true }).click();
  await expect(page).toHaveURL(JOURNAL);
  await expect(row).toHaveCount(0);
});

test.afterAll(async ({ browser, baseURL }) => {
  if (!visitId) return;
  const ctx = await browser.newContext({ baseURL });
  await ctx.addCookies([session(baseURL!)]);
  await ctx.request.post(`/api/visits/${visitId}/delete/`, { form: {}, headers: { accept: 'application/json' } });
  await ctx.close();
});
