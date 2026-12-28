import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { addPastVisits, addVisit, deleteVisit, InvalidVisitError, listVisits, setVisitDate } from '../../src/domain/collection';
import { cafeRegulars, leaderboard, rankOf, updateProfile } from '../../src/domain/leaderboard';
import { balance } from '../../src/domain/woffees';
import { exportAccount } from '../../src/domain/account';
import { POST as postPast } from '../../src/pages/api/visits/past';
import { apiCtx, LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
let u1: Awaited<ReturnType<typeof seedUser>>;
beforeEach(async () => {
  db = await seedWorld(12);
  // Le stockage persiste d'un test à l'autre dans un fichier : on repart de zéro.
  for (const t of ['visits', 'woffee_ledger', 'user_badges', 'user']) await env.DB.prepare(`DELETE FROM "${t}"`).run();
  u1 = await seedUser(db, 'u1');
});
const here = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 10 }); // sur place au café k<i>
const retroBalance = async () => (await db.select().from(s.woffeeLedger).where(eq(s.woffeeLedger.reason, 'retro'))).reduce((n, r) => n + r.amount, 0);

afterEach(() => { vi.useRealTimers(); });

describe('visites passées (souvenirs)', () => {
  it('+5 une seule fois par café, même avec plusieurs souvenirs', async () => {
    const r = await addPastVisits(db, 'u1', [{ cafeId: 'k1', visitedOn: '2024-03' }, { cafeId: 'k2' }], NOW);
    expect(r.added).toHaveLength(2);
    expect(r.added.every((v) => v.confirmation === 'declared')).toBe(true);
    const again = await addPastVisits(db, 'u1', [{ cafeId: 'k1', visitedOn: '2023-06-14' }], NOW);
    expect(again.added).toHaveLength(1);
    expect(again.woffees).toBe(0);
    expect(await retroBalance()).toBe(10);
  });

  it('rien si une autre visite de ce café a déjà rapporté', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' });
    const r = await addPastVisits(db, 'u1', [{ cafeId: 'k1', visitedOn: '2024-03' }], NOW);
    expect(r.added).toHaveLength(1);
    expect(await retroBalance()).toBe(0);
  });

  it('refuse une date future, avant 2000 ou mal formée, sans rien écrire', async () => {
    for (const visitedOn of ['2026-12-22', '2027-01', '1999-12', '2024-02-30', 'hier']) {
      await expect(addPastVisits(db, 'u1', [{ cafeId: 'k1' }, { cafeId: 'k2', visitedOn }], NOW)).rejects.toBeInstanceOf(InvalidVisitError);
    }
    expect(await listVisits(db, 'u1')).toHaveLength(0);
  });

  it('accepte une date inconnue (jour de saisie, marqué unknown) et le mois courant', async () => {
    const r = await addPastVisits(db, 'u1', [{ cafeId: 'k1' }, { cafeId: 'k2', visitedOn: '2026-12' }], NOW);
    expect(r.added.map((v) => [v.cafeId, v.visitedOn, v.retro])).toEqual([['k1', '2026-12-20', 'unknown'], ['k2', '2026-12-01', 'month']]);
  });

  it('5 souvenirs débloquent le timbre Bronze, jamais Local Legend', async () => {
    const r = await addPastVisits(db, 'u1', ['k1', 'k2', 'k3', 'k4', 'k5'].map((cafeId) => ({ cafeId, visitedOn: '2025-05' })), NOW);
    expect(r.newBadges).toContain('bronze:liege');
    const all = await addPastVisits(db, 'u1', Array.from({ length: 7 }, (_, i) => ({ cafeId: `k${i + 6}` })), NOW);
    expect(all.newBadges).toEqual(expect.arrayContaining(['argent:liege']));
    expect(all.newBadges).not.toContain('local-legend:liege');
    expect(all.completedCities).toEqual(['liege']); // visa complet, sans Local Legend
  });

  it('absents du classement et de la Couronne du comptoir', async () => {
    await updateProfile(db, 'u1', { handle: 'souvenirs', profilePublic: true, rankingOptIn: true });
    await addPastVisits(db, 'u1', [{ cafeId: 'k1', visitedOn: '2024-03' }, { cafeId: 'k2' }], NOW);
    expect(await leaderboard(db)).toEqual([]);
    expect((await rankOf(db, 'u1'))?.rank).toBeNull();
    expect((await cafeRegulars(db, 'k1')).crown).toBeNull();
  });

  it('une visite confirmée le même jour fusionne et garde la confirmation', async () => {
    await addPastVisits(db, 'u1', [{ cafeId: 'k1' }], NOW); // date inconnue → 2026-12-20
    const v = await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-20', position: here(1) });
    expect(v.confirmation).toBe('confirmed');
    expect(v.retro).toBeNull();
    const rows = await listVisits(db, 'u1');
    expect(rows).toHaveLength(1);
    // Et dans l'autre sens : un souvenir le jour d'une visite confirmée ne la touche pas.
    await addPastVisits(db, 'u1', [{ cafeId: 'k1', visitedOn: '2026-12-20' }], NOW);
    expect((await listVisits(db, 'u1')).map((r) => [r.confirmation, r.retro])).toEqual([['confirmed', null]]);
  });

  it('supprimer le souvenir qui a crédité reprend les woffees', async () => {
    const { added: [v] } = await addPastVisits(db, 'u1', [{ cafeId: 'k1', visitedOn: '2024-03' }], NOW);
    const before = await balance(db, 'u1'); // 5 + timbre First Sip (50, jamais repris)
    await deleteVisit(db, 'u1', v.id);
    expect(before - await balance(db, 'u1')).toBe(5);
  });

  it('60 éléments au plus par appel, domaine et API', async () => {
    const items = Array.from({ length: 61 }, () => ({ cafeId: 'k1' }));
    await expect(addPastVisits(db, 'u1', items, NOW)).rejects.toBeInstanceOf(InvalidVisitError);
    const req = new Request('https://wheres.coffee/api/visits/past/', {
      method: 'POST', body: JSON.stringify({ items }), headers: { 'content-type': 'application/json', accept: 'application/json' },
    });
    expect((await postPast(apiCtx(req, u1))).status).toBe(422);
  });

  it('API : formulaire (mois ou date inconnue), JSON, café invisible', async () => {
    const fd = new FormData();
    fd.append('cafeId', 'k1'); fd.set('when-k1', '2024-03');
    fd.append('cafeId', 'k2'); fd.set('when-k2', '');
    fd.set('next', '/fr/passport/');
    const res = await postPast(apiCtx(new Request('https://wheres.coffee/api/visits/past/', { method: 'POST', body: fd }), u1));
    expect(res.status).toBe(303);
    expect(res.headers.get('location')).toBe('/fr/passport/?souvenirs=2&woffees=60&timbres=bonjour-cafe%2Cfirst-sip');
    const json = (body: unknown) => postPast(apiCtx(new Request('https://wheres.coffee/api/visits/past/', {
      method: 'POST', body: JSON.stringify(body), headers: { 'content-type': 'application/json', accept: 'application/json' },
    }), u1));
    expect(await (await json({ items: [{ cafeId: 'k3', visitedOn: '2020-01-05' }] })).json()).toEqual({ added: 1, woffees: 5, newBadges: [], stickers: [], completedCities: [] });
    expect((await json({ items: [{ cafeId: 'nope' }] })).status).toBe(404);
  });

  it('API : le même envoi (même `cle`) renvoyé un autre jour ne compte pas deux fois', async () => {
    vi.useFakeTimers({ toFake: ['Date'], now: NOW });
    const send = async (cle: unknown, items: object[], user = u1) => {
      const res = await postPast(apiCtx(new Request('https://wheres.coffee/api/visits/past/', {
        method: 'POST', body: JSON.stringify({ cle, items }), headers: { 'content-type': 'application/json', accept: 'application/json' },
      }), user));
      return res.ok ? ((await res.json()) as { added: number }).added : res.status;
    };
    const items = [{ cafeId: 'k1' }, { cafeId: 'k2', visitedOn: '2024-03' }];
    expect(await send('envoi-0001', items)).toBe(2);
    const before = await balance(db, 'u1'), k2 = (await listVisits(db, 'u1')).find((v) => v.cafeId === 'k2')!;
    await setVisitDate(db, 'u1', k2.id, '2024-03-09', NOW); // corrigé avant le renvoi : c'est toujours le même souvenir
    vi.setSystemTime(+NOW + 2 * 864e5);
    expect(await send('envoi-0001', items)).toBe(0);
    expect(await listVisits(db, 'u1')).toHaveLength(2);
    expect(await balance(db, 'u1')).toBe(before);
    expect(await send('envoi-0001', [...items, { cafeId: 'k3' }])).toBe(1); // un café de plus n'est pas perdu
    expect(await send('envoi-0002', [{ cafeId: 'k1' }])).toBe(1); // autre envoi
    expect(await send('envoi-0001', items, await seedUser(db, 'u2'))).toBe(2); // la clé d'un membre ne bloque pas un autre
    for (const bad of ['court', 'a'.repeat(65), 'avec espace', 12345678]) expect(await send(bad, items)).toBe(422);
  });

  it('l’export RGPD contient la précision du souvenir', async () => {
    await addPastVisits(db, 'u1', [{ cafeId: 'k1', visitedOn: '2024-03' }], NOW);
    expect((await exportAccount(db, 'u1'))?.visits[0]).toMatchObject({ cafeId: 'k1', visitedOn: '2024-03-01', retro: 'month' });
  });
});
