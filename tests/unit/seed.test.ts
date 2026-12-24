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
    expect(n!.n).toBe(c.sources.length + 1); // + la source de l'annonce « travailler »
  });

  it('travailler : le tag demande le Wi-Fi annoncé, « un lieu où travailler » ne pose que la spécialité, chaque annonce a sa source', async () => {
    const row = (slug: string) => one<{ tags: string; specialties: string; url: string | null }>(
      `SELECT c.tags, c.specialties, f.source_url url FROM cafes c LEFT JOIN field_sources f ON f.cafe_id = c.id AND f.field = 'teletravail' WHERE c.slug = '${slug}'`);
    const utamu = (await row('utamu-coffee-n-pastries'))!, grand = (await row('grand-maison'))!, mog = (await row('le-mog-coffee'))!;
    expect(JSON.parse(utamu.tags)).toContain('teletravail');
    expect(JSON.parse(utamu.specialties)).toContain('télétravail');
    expect(utamu.url).toBe('https://utamu.eu/#faq');
    expect(JSON.parse(grand.tags)).not.toContain('teletravail');
    expect(JSON.parse(grand.specialties)).toContain('télétravail');
    expect(grand.url).toBe('https://grandmaison.be/');
    expect([JSON.parse(mog.tags).includes('teletravail'), JSON.parse(mog.specialties).includes('télétravail'), mog.url]).toEqual([false, false, null]);
    // Toute annonce relevée porte sa citation, son URL et sa date.
    for (const c of candidats) {
      const w = (c.indices_teletravail_terrasse_accessibilite_chiens as { teletravail?: Record<string, unknown> | null } | null)?.teletravail;
      if (w) expect([c.slug, typeof w.citation, typeof w.source, typeof w.date, Array.isArray(w.annonce)]).toEqual([c.slug, 'string', 'string', 'string', true]);
    }
  });

  it('la collection liege-reference v1 contient exactement la sélection', async () => {
    const r = await env.DB.prepare(
      "SELECT c.slug FROM collection_items i JOIN collections k ON k.id=i.collection_id JOIN cafes c ON c.id=i.cafe_id WHERE k.slug='liege-reference' AND i.version=1",
    ).all<{ slug: string }>();
    expect(r.results.map((x) => x.slug).sort()).toEqual([...selection.slugs].sort());
  });

  it('rejoué après une fermeture : la sélection de référence ne compte plus le café fermé', async () => {
    const closed = selection.slugs[0];
    await env.DB.prepare("UPDATE cafes SET status='closed' WHERE slug=?").bind(closed).run();
    // Les deux dernières instructions du seed reconstruisent la sélection depuis les statuts en base.
    await env.DB.batch(buildSeedStatements(all, selection).slice(-2).map((s: string) => env.DB.prepare(s)));
    const r = await env.DB.prepare("SELECT c.slug FROM collection_items i JOIN cafes c ON c.id=i.cafe_id").all<{ slug: string }>();
    expect(r.results.map((x) => x.slug).sort()).toEqual(selection.slugs.filter((s) => s !== closed).sort());
    await env.DB.prepare("UPDATE cafes SET status='published' WHERE slug=?").bind(closed).run();
    await env.DB.batch(buildSeedStatements(all, selection).slice(-2).map((s: string) => env.DB.prepare(s)));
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

  it('photo décrite à la main : son texte passe avant la formule automatique', () => {
    const photo = { n: 1, r2_key: 'cafes/x/2.webp', source_url: 'https://wheres.coffee', author: "Where's Coffee?", platform: "Where's Coffee?", retrieved_at: '2026-12-24' };
    const sql = (m: object) => buildSeedStatements([candidats[0]], selection, { media: { [candidats[0].slug]: [m] } }).find((s: string) => s.startsWith('INSERT INTO cafe_media'));
    expect(sql(photo)).toContain('Devanture de ');
    expect(sql({ ...photo, alt: 'Un fauteuil' })).toContain("'Un fauteuil'");
  });

  it('rejouer le seed ne touche ni une fiche gérée, ni un statut posé par set-status', async () => {
    const id = (await one<{ id: string }>("SELECT id FROM cafes WHERE slug='le-mog-coffee'"))!.id;
    await env.DB.batch([
      env.DB.prepare("INSERT INTO user (id, name, email, email_verified, created_at, updated_at) VALUES ('own', 'O', 'o@x.be', 1, 0, 0) ON CONFLICT DO NOTHING"),
      env.DB.prepare('INSERT INTO business_managers (cafe_id, user_id, granted_at) VALUES (?, ?, 0)').bind(id, 'own'),
      env.DB.prepare("UPDATE cafes SET website = 'https://gerant.example' WHERE id = ?").bind(id),
      env.DB.prepare("UPDATE opening_hours SET closes = '22:00' WHERE cafe_id = ?").bind(id),
      env.DB.prepare("UPDATE cafes SET status = 'closed' WHERE slug = 'grain-liege'"),
    ]);
    const stmts: string[] = buildSeedStatements(all, selection, { hours: { 'le-mog-coffee': [[[0, 1, 2, 3, 4, 5], '08:00', '18:00']] } });
    await env.DB.batch(stmts.map((s) => env.DB.prepare(s)));
    expect((await one<{ w: string }>(`SELECT website w FROM cafes WHERE id = '${id}'`))!.w).toBe('https://gerant.example');
    expect((await one<{ n: number }>(`SELECT count(*) n FROM opening_hours WHERE cafe_id = '${id}' AND closes = '22:00'`))!.n).toBe(6);
    expect((await one<{ s: string }>("SELECT status s FROM cafes WHERE slug = 'grain-liege'"))!.s).toBe('closed');
  });
});
