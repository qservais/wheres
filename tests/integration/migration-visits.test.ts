import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { expect, it } from 'vitest';

it('0001 fusionne les visites en double (membre, café, jour) avant l’index unique, sans perdre note ni confirmation', async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS.slice(0, 1));
  const db = env.DB;
  await db.batch([
    db.prepare("INSERT INTO countries (id, slug, name_fr, currency) VALUES ('be', 'be', 'Belgique', 'EUR')"),
    db.prepare("INSERT INTO cities (id, country_id, slug, name_fr, lat, lon, updated_at) VALUES ('lg', 'be', 'liege', 'Liège', 50, 5, 0)"),
    db.prepare("INSERT INTO cafes (id, city_id, slug, name, address, lat, lon, created_at, updated_at) VALUES ('k1', 'lg', 'k1', 'K1', 'x', 50, 5, 0, 0)"),
    db.prepare("INSERT INTO user (id, name, email, created_at, updated_at) VALUES ('u1', 'u1', 'u1@example.com', 0, 0)"),
    db.prepare(`INSERT INTO visits (id, user_id, cafe_id, visited_on, confirmation, note_private, photo_r2_key, created_at) VALUES
      ('a', 'u1', 'k1', '2026-12-01', 'declared', 'note a', NULL, 1),
      ('b', 'u1', 'k1', '2026-12-01', 'confirmed', 'note b', 'visits/u1/b', 2),
      ('c', 'u1', 'k1', '2026-12-02', 'declared', NULL, NULL, 3)`),
  ]);
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  const { results } = await db.prepare('SELECT id, confirmation, note_private, photo_r2_key FROM visits ORDER BY id').all();
  expect(results).toEqual([
    { id: 'a', confirmation: 'confirmed', note_private: 'note a\nnote b', photo_r2_key: 'visits/u1/b' },
    { id: 'c', confirmation: 'declared', note_private: null, photo_r2_key: null },
  ]);
});
