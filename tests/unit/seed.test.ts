import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it } from 'vitest';
import { buildSeedStatements, buildSeedSql, EDITORIAL_AUTHOR } from '../../scripts/seed-liege.mjs';
import candidats from '../../data/liege/candidats.json';
import selection from '../../data/liege/selection.json';

// Un candidat hors sélection pour vérifier le statut draft.
const extra = { ...candidats[0], slug: 'hors-selection', nom: 'Hors sélection', facebook: null, instagram: null };
const all = [...candidats, extra];

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  const stmts: string[] = buildSeedStatements(all, selection, {
    media: { 'utamu-coffee-n-pastries': [{ n: 1, r2_key: 'cafes/x/1.webp', source_url: 'https://utamu.eu/', author: 'UTAMU', platform: 'site officiel', retrieved_at: '2026-12-20' }] },
    hours: { 'le-mog-coffee': [[[0, 1, 2, 3, 4, 5], '08:00', '18:00']] },
  });
  await env.DB.batch(stmts.map((s) => env.DB.prepare(s)));
  // Rejouable : un second passage ne doit ni échouer ni dupliquer.
  await env.DB.batch(stmts.map((s) => env.DB.prepare(s)));
});

const one = <T>(sql: string) => env.DB.prepare(sql).first<T>();

describe('seed Liège', () => {
  it('seuls les slugs de la sélection sont publiés, les autres en draft', async () => {
    const pub = await env.DB.prepare("SELECT slug FROM cafes WHERE status='published'").all<{ slug: string }>();
    expect(pub.results.map((r) => r.slug).sort()).toEqual([...selection.slugs].sort());
    expect((await one<{ status: string }>("SELECT status FROM cafes WHERE slug='hors-selection'"))!.status).toBe('draft');
  });

  it('un champ null reste NULL (pas de chaîne vide)', async () => {
    const r = await one<{ facebook: string | null; phone: string | null }>("SELECT facebook, phone FROM cafes WHERE slug='hors-selection'");
    expect(r!.facebook).toBeNull();
    expect(r!.phone).toBeNull();
    expect(buildSeedSql(all, selection)).not.toMatch(/, '',/);
  });

  it('chaque source produit une ligne field_sources', async () => {
    const c = candidats.find((x) => x.slug === 'utamu-coffee-n-pastries')!;
    const n = await one<{ n: number }>("SELECT count(*) n FROM field_sources f JOIN cafes c ON c.id=f.cafe_id WHERE c.slug='utamu-coffee-n-pastries'");
    expect(n!.n).toBe(c.sources.length);
  });

  it('la collection liege-reference v1 contient exactement la sélection', async () => {
    const r = await env.DB.prepare(
      "SELECT c.slug FROM collection_items i JOIN collections k ON k.id=i.collection_id JOIN cafes c ON c.id=i.cafe_id WHERE k.slug='liege-reference' AND i.version=1",
    ).all<{ slug: string }>();
    expect(r.results.map((x) => x.slug).sort()).toEqual([...selection.slugs].sort());
  });

  it("l'éditorial est signé et les fiches à confirmer n'ont pas de date de vérification", async () => {
    const authors = await env.DB.prepare('SELECT DISTINCT editorial_author a FROM cafes WHERE editorial_fr IS NOT NULL').all<{ a: string }>();
    expect(authors.results.map((r) => r.a)).toEqual([EDITORIAL_AUTHOR]);
    const tc = await env.DB.prepare('SELECT slug FROM cafes WHERE verified_at IS NULL').all<{ slug: string }>();
    expect(tc.results.map((r) => r.slug).sort()).toEqual([...selection.a_confirmer].sort());
  });

  it('horaires et médias crédités', async () => {
    expect((await one<{ n: number }>('SELECT count(*) n FROM opening_hours'))!.n).toBe(6);
    const m = await one<{ author: string; platform: string }>('SELECT author, platform FROM cafe_media');
    expect(m).toEqual({ author: 'UTAMU', platform: 'site officiel' });
  });
});
