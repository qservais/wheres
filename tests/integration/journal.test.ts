import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { type JournalFilters, journalCafes, journalCount, journalPage, listVisits } from '../../src/domain/collection';
import { cafeRegulars, crownsOf } from '../../src/domain/leaderboard';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

const ALL: JournalFilters = { ville: '', statut: '', annee: '', cafe: '' };
let db: Db;
const add = (id: string, cafe: number, visitedOn: string, more: Partial<typeof s.visits.$inferInsert> = {}, userId = 'u1') =>
  db.insert(s.visits).values({ id, userId, cafeId: `k${cafe}`, visitedOn, confirmation: 'declared', createdAt: NOW, ...more });
/** Toutes les tranches, l'une après l'autre. */
async function walk(f: JournalFilters, limit: number, between?: () => Promise<unknown>) {
  const ids: string[] = []; let after: string | null = '';
  do { const p = await journalPage(db, 'u1', f, { limit, after }); ids.push(...p.visits.map((v) => v.id)); after = p.next; await between?.(); between = undefined; } while (after);
  return ids;
}

beforeEach(async () => {
  db = await seedWorld(12);
  await db.delete(s.user);
  for (const u of ['u1', 'u2', 'u3']) await seedUser(db, u);
  // Même jour et même instant de saisie : seul l'identifiant départage. Deux souvenirs sans date ferment la marche.
  for (let i = 1; i <= 12; i++) await add(`v${String(i).padStart(2, '0')}`, i, i <= 6 ? '2026-12-01' : `2025-0${i - 6}-10`, i % 3 ? {} : { confirmation: 'confirmed' });
  await add('w1', 1, '2026-12-19', { retro: 'unknown' });
  await add('w2', 2, '2026-12-19', { retro: 'unknown' });
  await add('w3', 3, '2024-05-01', { retro: 'month' });
  await add('x1', 1, '2026-12-02', { notePrivate: 'à u2' }, 'u2');
});

describe('journal par tranches', () => {
  it('chaque passage une fois, du plus récent au plus ancien, sans date en dernier, jamais ceux d’un autre', async () => {
    const all = await walk(ALL, 100);
    expect(all).toHaveLength(15);
    expect(all.slice(-3)).toEqual(['w3', 'w2', 'w1']);
    for (const n of [1, 2, 4, 7]) expect(await walk(ALL, n), `tranches de ${n}`).toEqual(all);
    expect(new Set(all)).toEqual(new Set((await listVisits(db, 'u1')).map((v) => v.id)));
  });

  it('un passage ajouté pendant la lecture ne décale rien', async () => {
    const all = await walk(ALL, 100);
    expect(await walk(ALL, 4, () => add('z1', 9, '2026-12-20'))).toEqual(all);
  });

  it('un curseur trafiqué repart du début au lieu d’échouer', async () => {
    expect((await journalPage(db, 'u1', ALL, { limit: 2, after: "0' OR 1=1" })).visits).toHaveLength(2);
  });

  it('filtres et comptes : mêmes résultats en base que sur l’historique complet', async () => {
    const h = await listVisits(db, 'u1');
    const cases: [Partial<JournalFilters>, (v: (typeof h)[number]) => boolean][] = [
      [{ statut: 'souvenir' }, (v) => !!v.retro], [{ statut: 'confirmed' }, (v) => !v.retro && v.confirmation === 'confirmed'], [{ statut: 'declared' }, (v) => !v.retro && v.confirmation === 'declared'],
      [{ annee: '2025' }, (v) => v.visitedOn.startsWith('2025')], [{ annee: '2026' }, (v) => v.retro !== 'unknown' && v.visitedOn.startsWith('2026')],
      [{ cafe: 'k3' }, (v) => v.cafeId === 'k3'], [{ ville: 'lg' }, () => true], [{ ville: 'liege' }, () => true], [{ ville: 'lg', cafe: 'k3', annee: '2024' }, (v) => v.id === 'w3'], [{ ville: 'autre' }, () => false],
    ];
    for (const [f, keep] of cases) {
      const want = h.filter(keep).map((v) => v.id).sort(), full = { ...ALL, ...f };
      expect((await walk(full, 2)).sort(), JSON.stringify(f)).toEqual(want);
      expect(await journalCount(db, 'u1', full), JSON.stringify(f)).toBe(want.length);
    }
  });

  it('cafés du passeport : passages, dernière date connue, années', async () => {
    const by = new Map((await journalCafes(db, 'u1')).map((c) => [c.cafeId, c]));
    expect(by.size).toBe(12);
    expect(by.get('k1')).toMatchObject({ n: 2, last: '2026-12-01', years: '2026' }); // le souvenir sans date ne donne ni jour ni année
    expect(by.get('k3')!.years!.split(',').sort()).toEqual(['2024', '2026']);
  });
});

it('couronnes en une lecture : les mêmes que le classement de chaque café, à égalité comprise', async () => {
  const who = [['u1', { handle: 'un', profilePublic: true }], ['u2', { handle: 'deux', rankingOptIn: true }], ['u3', { handle: 'trois' }]] as const;
  await db.delete(s.visits);
  for (const [id, set] of who) await db.insert(s.user).values({ id, name: id, email: `${id}@example.com`, createdAt: NOW, updatedAt: NOW, ...set }).onConflictDoUpdate({ target: s.user.id, set });
  let n = 0;
  const stamp = (u: string, cafe: number, day: string) => add(`c${++n}`, cafe, day, { confirmation: 'confirmed', createdAt: new Date(+NOW + n * 1000) }, u);
  await stamp('u1', 1, '2026-12-01'); await stamp('u2', 1, '2026-12-01'); // même jour : le premier saisi
  await stamp('u2', 2, '2026-12-01'); await stamp('u2', 2, '2026-12-02'); await stamp('u1', 2, '2026-12-03');
  for (const d of ['01', '02', '03']) await stamp('u3', 3, `2026-12-${d}`); // sans profil public ni classement : pas de couronne
  await stamp('u1', 3, '2026-12-04');
  for (const [u] of who) {
    const want: string[] = [];
    for (const k of ['k1', 'k2', 'k3']) if ((await cafeRegulars(db, k, { limit: 1 })).crown?.userId === u) want.push(k);
    expect((await crownsOf(db, u)).map((c) => c.id).sort(), u).toEqual(want);
  }
  expect((await crownsOf(db, 'u1')).map((c) => c.id)).toEqual(['k1', 'k3']);
  expect((await evaluateBadges(db, 'u1', NOW, { award: false })).info['local-legend:liege'].description).toContain('12 cafés de Liège');
});
