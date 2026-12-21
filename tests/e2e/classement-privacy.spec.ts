import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';

// Classement et confidentialité, sans session : public/privé × participe/ne participe pas, puis retrait.
// Quatre comptes locaux @example.test posés dans la D1 locale (wrangler --local), supprimés à la fin. Jamais la prod.
const sql = (command: string) => execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--command', command], { stdio: 'pipe' });
const ACCOUNTS = [
  { id: 'e2e-rank-pub-in', pub: 1, opt: 1 },
  { id: 'e2e-rank-priv-in', pub: 0, opt: 1 },
  { id: 'e2e-rank-pub-out', pub: 1, opt: 0 },
  { id: 'e2e-rank-priv-out', pub: 0, opt: 0 },
];
const clean = () => sql(`DELETE FROM user WHERE id LIKE 'e2e-rank-%'`); // visites en cascade

test.describe.configure({ mode: 'serial' });

test.beforeAll(() => {
  clean();
  const now = Date.now();
  sql(ACCOUNTS.map((a) => `INSERT INTO user (id, name, email, email_verified, created_at, updated_at, handle, profile_public, ranking_opt_in)
    VALUES ('${a.id}', '${a.id}', '${a.id}@example.test', 1, ${now}, ${now}, '${a.id}', ${a.pub}, ${a.opt});
    INSERT INTO visits (id, user_id, cafe_id, visited_on, confirmation, created_at)
    SELECT '${a.id}-v', '${a.id}', id, '2026-12-01', 'confirmed', ${now} FROM cafes ORDER BY id LIMIT 1;`).join('\n'));
});
test.afterAll(clean);

test('classement : participants seulement, lien vers la page membre pour les profils publics seulement', async ({ page }) => {
  const res = await page.goto('/fr/classement/');
  expect(res!.headers()['cache-control']).toBe('private, no-store'); // jamais en cache partagé : un retrait se voit aussitôt
  await expect(page.getByText('Seuls les cafés confirmés sur place comptent.')).toBeVisible();
  await expect(page.getByText('Le classement affiche les pseudos des membres qui y participent.', { exact: false })).toBeVisible();

  const main = page.locator('main');
  await expect(main.getByRole('link', { name: 'e2e-rank-pub-in' })).toHaveAttribute('href', '/fr/membres/e2e-rank-pub-in/');
  await expect(main.getByText('e2e-rank-priv-in', { exact: true })).toBeVisible();
  await expect(main.getByRole('link', { name: 'e2e-rank-priv-in' })).toHaveCount(0);
  await expect(main.getByText('e2e-rank-pub-out')).toHaveCount(0);
  await expect(main.getByText('e2e-rank-priv-out')).toHaveCount(0);
  // Rien d'autre que le pseudo : ni e-mail, ni identifiant interne.
  expect(await page.content()).not.toContain('@example.test');
});

test('page membre : 404 pour un profil privé, même participant ; ouverte pour un profil public', async ({ page }) => {
  for (const id of ['e2e-rank-priv-in', 'e2e-rank-priv-out']) expect((await page.goto(`/fr/membres/${id}/`))!.status()).toBe(404);
  const pubIn = await page.goto('/fr/membres/e2e-rank-pub-in/');
  expect(pubIn!.status()).toBe(200);
  expect(pubIn!.headers()['cache-control']).toBe('public, s-maxage=60');
  expect((await page.goto('/fr/membres/e2e-rank-pub-out/'))!.status()).toBe(200);
  await expect(page.locator('.facts dd').first()).toHaveText('–'); // ne participe pas : pas de rang affiché
});

test('retrait du classement : le pseudo disparaît au rechargement', async ({ page }) => {
  sql(`UPDATE user SET ranking_opt_in = 0 WHERE id IN ('e2e-rank-pub-in', 'e2e-rank-priv-in')`);
  await page.goto('/fr/classement/');
  await expect(page.locator('main').getByText(/e2e-rank-/)).toHaveCount(0);
  expect((await page.goto('/fr/membres/e2e-rank-pub-in/'))!.status()).toBe(200); // le profil public, lui, ne change pas
});
