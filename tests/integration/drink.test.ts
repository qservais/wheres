import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { exportAccount } from '../../src/domain/account';
import { addVisit, deleteVisit } from '../../src/domain/collection';
import { visitTicket } from '../../src/domain/ticket';
import { balance } from '../../src/domain/woffees';
import { POST as postDrink } from '../../src/pages/api/visits/[id]/drink';
import { POST as postVisit } from '../../src/pages/api/visits';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

// « Qu'as-tu pris ? » : une boisson par visite, facultative, jamais récompensée.
let db: Db;
let u1: Awaited<ReturnType<typeof seedUser>>, u2: Awaited<ReturnType<typeof seedUser>>;
let visitId: string;
beforeEach(async () => {
  db = await seedWorld(2);
  u1 = await seedUser(db, 'u1');
  u2 = await seedUser(db, 'u2');
  visitId = (await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' })).id;
});

const form = (fields: Record<string, string>) => { const fd = new FormData(); for (const [k, v] of Object.entries(fields)) fd.set(k, v); return fd; };
const drinkReq = (fields: Record<string, string>, json = true) =>
  new Request('https://wheres.coffee/api/visits/x/drink/', { method: 'POST', body: form(fields), headers: json ? { accept: 'application/json' } : {} });
const stored = async () => (await db.select({ drink: s.visits.drink }).from(s.visits).where(eq(s.visits.id, visitId)).get())?.drink;

describe('boisson d’une visite', () => {
  it('enregistrée, modifiée puis effacée, sans un woffee de plus', async () => {
    const before = await balance(db, 'u1');
    const res = await postDrink(apiCtx(drinkReq({ drink: 'flat-white' }), u1, { id: visitId }));
    expect(await res.json()).toEqual({ drink: 'flat-white' });
    expect(await stored()).toBe('flat-white');
    await postDrink(apiCtx(drinkReq({ drink: 'matcha' }), u1, { id: visitId }));
    expect(await stored()).toBe('matcha');
    expect(await (await postDrink(apiCtx(drinkReq({ drink: '' }), u1, { id: visitId }))).json()).toEqual({ drink: null });
    expect(await stored()).toBeNull();
    expect(await balance(db, 'u1')).toBe(before);
  });

  it('sans JS : 303 vers `next`, chemin interne seulement', async () => {
    const res = await postDrink(apiCtx(drinkReq({ drink: 'chai', next: '/fr/passport/journal/?annee=2026#v-1' }, false), u1, { id: visitId }));
    expect([res.status, res.headers.get('location')]).toEqual([303, '/fr/passport/journal/?annee=2026#v-1']);
    const out = await postDrink(apiCtx(drinkReq({ drink: 'chai', next: 'https://ailleurs.example/' }, false), u1, { id: visitId }));
    expect(out.headers.get('location')).toBe('/fr/passport/journal/');
  });

  it('refusée pour la visite d’un autre membre, pour une boisson hors liste et sans session', async () => {
    const was = await stored(); // la base est partagée par les tests du fichier
    expect((await postDrink(apiCtx(drinkReq({ drink: 'latte' }), u2, { id: visitId }))).status).toBe(404);
    expect((await postDrink(apiCtx(drinkReq({ drink: 'champagne' }), u1, { id: visitId }))).status).toBe(422);
    await expect(postDrink(apiCtx(drinkReq({ drink: 'latte' }), null, { id: visitId }))).rejects.toMatchObject({ response: { status: 401 } });
    expect(await stored()).toBe(was);
  });

  it('entre dans l’export du compte et disparaît avec la visite', async () => {
    await postDrink(apiCtx(drinkReq({ drink: 'filtre' }), u1, { id: visitId }));
    expect((await exportAccount(db, 'u1'))!.visits).toEqual([expect.objectContaining({ id: visitId, drink: 'filtre' })]);
    await deleteVisit(db, 'u1', visitId);
    expect((await exportAccount(db, 'u1'))!.visits).toEqual([]);
  });

  it('une nouvelle visite le même jour (fusion) garde la boisson déjà notée', async () => {
    await postDrink(apiCtx(drinkReq({ drink: 'espresso' }), u1, { id: visitId }));
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', notePrivate: 'encore' });
    expect(await stored()).toBe('espresso');
  });

  it('ticket de tampon : porte la visite de la requête, jamais celle d’un autre membre ni d’un autre café', async () => {
    const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: form({ cafeId: 'k2', visitedOn: '2026-12-02' }), headers: { accept: 'application/json' } }), u1));
    const { visit, ticket } = await res.json() as { visit: { id: string }; ticket: { visit: { id: string; drink: string | null } | null } };
    expect(ticket.visit).toEqual({ id: visit.id, drink: null });
    const at = [new Date(0), new Date(1)] as const;
    expect((await visitTicket(db, 'u2', 'k2', ...at, 'fr', visit.id)).visit).toBeNull();
    expect((await visitTicket(db, 'u1', 'k1', ...at, 'fr', visit.id)).visit).toBeNull();
    expect((await visitTicket(db, 'u1', 'k2', ...at, 'fr')).visit).toBeNull();
    // Sans JS : la redirection nomme la visite, pour que le ticket rendu par le serveur propose les pastilles.
    const redirect = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: form({ cafeId: 'k2', visitedOn: '2026-12-02', next: '/fr/belgique/liege/cafe-2/' }) }), u1));
    expect(redirect.headers.get('location')).toMatch(new RegExp(`ticket=\\d+-\\d+-${visit.id}#ticket$`));
  });
});
