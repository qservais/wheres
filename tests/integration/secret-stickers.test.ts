import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { addVisit, toggleFavorite } from '../../src/domain/collection';
import { evaluateSecrets, markSecretsSeen, mySecrets, recordActivityDay } from '../../src/domain/secret-stickers';
import { balance } from '../../src/domain/woffees';
import { SCC } from '../../src/secret/scc/catalog';
import { LIEGE, seedUser, seedWorld } from '../helpers/fixtures';

const onSite = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 10 });
const confirm = (u: string, i: number, day: string) => addVisit(db, u, { cafeId: `k${i}`, visitedOn: day, position: onSite(i) });
const declare = (u: string, i: number, day: string) => addVisit(db, u, { cafeId: `k${i}`, visitedOn: day });

let db: Db;
beforeEach(async () => {
  db = await seedWorld(6);
  await db.batch([db.delete(s.secretStickers), db.delete(s.favoriteAdds), db.delete(s.activityDays), db.delete(s.user)]);
  await seedUser(db, 'ana');
  await seedUser(db, 'bob');
});

describe('Secret Coffee Club : attribution', () => {
  it('Double escale : deux cafés confirmés le même jour → attribué une seule fois, sans woffees', async () => {
    await confirm('ana', 1, '2026-12-01');
    await confirm('ana', 2, '2026-12-01');
    const before = await balance(db, 'ana');
    expect(await evaluateSecrets(db, 'ana')).toEqual([SCC.doubleEscale]);
    expect(await evaluateSecrets(db, 'ana')).toEqual([]); // rejeu : rien de nouveau
    expect(await balance(db, 'ana')).toBe(before);
    expect(await mySecrets(db, 'bob')).toEqual([]); // autre compte : rien
  });

  it('deux évaluations simultanées : un seul gagnant', async () => {
    await confirm('ana', 1, '2026-12-01');
    await confirm('ana', 2, '2026-12-01');
    const [a, b] = await Promise.all([evaluateSecrets(db, 'ana'), evaluateSecrets(db, 'ana')]);
    expect([...a, ...b]).toEqual([SCC.doubleEscale]);
  });

  it('visites déclarées : aucun secret de visite', async () => {
    await declare('ana', 1, '2026-12-01');
    await declare('ana', 2, '2026-12-01');
    expect(await evaluateSecrets(db, 'ana')).toEqual([]);
  });

  it('heure de confirmation enregistrée, jamais pour une visite déclarée', async () => {
    const d = await declare('ana', 3, '2026-12-02');
    expect(d.confirmedAt).toBeNull();
    const c = await confirm('ana', 3, '2026-12-02'); // même jour : la visite passe confirmée
    expect(c.confirmedAt).toBeInstanceOf(Date);
  });

  it('Coché ! : premier ajout conservé après retrait ; remettre ne crée pas de second ajout', async () => {
    for (const i of [1, 2, 3]) await toggleFavorite(db, 'ana', `k${i}`);
    await toggleFavorite(db, 'ana', 'k1'); // retrait
    await toggleFavorite(db, 'ana', 'k1'); // remis
    expect((await db.select().from(s.favoriteAdds).where(eq(s.favoriteAdds.userId, 'ana'))).length).toBe(3);
    for (const i of [1, 2, 3]) await confirm('ana', i, `2026-12-0${i + 1}`);
    expect(await evaluateSecrets(db, 'ana')).toContain(SCC.coche);
  });

  it('Coché ! : ajout après la visite → non', async () => {
    for (const i of [1, 2, 3]) await confirm('ana', i, `2026-12-0${i + 1}`);
    for (const i of [1, 2, 3]) await toggleFavorite(db, 'ana', `k${i}`);
    expect(await evaluateSecrets(db, 'ana')).not.toContain(SCC.coche);
  });

  it('Toujours là : 100 passages le même jour = 1 jour ; purge au-delà de 31 jours', async () => {
    const now = new Date('2026-12-21T10:00:00Z');
    const firsts = await Promise.all(Array.from({ length: 100 }, () => recordActivityDay(db, 'ana', now)));
    expect(firsts.filter(Boolean)).toHaveLength(1);
    await db.insert(s.activityDays).values({ userId: 'ana', day: '2026-10-01' });
    await recordActivityDay(db, 'ana', new Date('2026-12-22T10:00:00Z'));
    expect((await db.select().from(s.activityDays).where(eq(s.activityDays.userId, 'ana'))).map((r) => r.day).sort()).toEqual(['2026-12-21', '2026-12-22']);
  });

  it('Toujours là : 7 jours d’activité → attribué', async () => {
    for (let d = 15; d <= 21; d++) await recordActivityDay(db, 'ana', new Date(`2026-12-${d}T10:00:00Z`));
    expect(await evaluateSecrets(db, 'ana', new Date('2026-12-21T12:00:00Z'))).toEqual([SCC.toujoursLa]);
  });

  it('révélation vue une seule fois ; suppression du compte efface les secrets', async () => {
    await confirm('ana', 1, '2026-12-01');
    await confirm('ana', 2, '2026-12-01');
    await evaluateSecrets(db, 'ana');
    expect((await mySecrets(db, 'ana')).filter((x) => !x.seen)).toHaveLength(1);
    await markSecretsSeen(db, 'ana');
    expect((await mySecrets(db, 'ana')).filter((x) => !x.seen)).toHaveLength(0);
    await db.delete(s.user).where(eq(s.user.id, 'ana'));
    expect(await db.select().from(s.secretStickers)).toEqual([]);
  });
});
