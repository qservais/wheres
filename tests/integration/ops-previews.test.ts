import { env } from 'cloudflare:workers';
import { reset } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { OPS_ACTOR } from '../../src/domain/audit';
import { createClaim, decideClaim, decideEdit, submitOwnerEdit } from '../../src/domain/claims';
import { confirmed } from '../../src/domain/ops/engine';
import { cafeStates, claimState, confirmPlace, createOffer, editState, groupStates, mediaState, memberState, offerState, setCafeGroup, updateOffer } from '../../scripts/ops/ops';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => { await reset(); db = await seedWorld(3); await seedUser(db, 'own'); });
const arrive = () => db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'own', grantedAt: NOW });
const leave = () => db.delete(s.businessManagers);

/** Un code obtenu sur `show` ne doit plus servir après `change` : rien n'est exécuté. */
async function stale(show: () => Promise<unknown>, change: () => Promise<unknown>) {
  const go = (code?: string) => confirmed(['essai'], code, show, async () => { throw new Error('exécuté'); });
  const { code } = await go() as { code: string };
  await expect(go(code)).rejects.toThrow('exécuté'); // rien n'a bougé : le code vaut
  await change();
  await expect(go(code)).rejects.toThrow(/ne correspond pas/);
}

describe('aperçus des commandes historiques : la valeur réellement remplacée', () => {
  it('demande d’un gérant : le champ relu sur la fiche, pas celui du jour de la demande', async () => {
    await arrive();
    for (const [champ, propose, autre] of [['name', 'Nom voulu', 'Nom corrigé'], ['address', 'Rue Voulue 1', 'Rue Corrigée 2']] as const) {
      const [{ id }] = await submitOwnerEdit(db, 'own', 'k1', { [champ]: propose });
      const show = () => editState(db, id), avant = (await show()).alaDemande;
      expect(await show()).toMatchObject({ champ, maintenant: avant, propose, tenuParSonGerant: true });
      await stale(show, () => db.update(s.cafes).set({ [champ]: autre }).where(eq(s.cafes.id, 'k1')));
      expect(await show()).toMatchObject({ maintenant: autre, alaDemande: avant });
      await decideEdit(db, env.MEDIA, OPS_ACTOR, id, 'refused', 'non');
    }
    const [{ id }] = await submitOwnerEdit(db, 'own', 'k1', { photo: { r2Key: 'owner/k1/x', credit: 'Ana' } });
    await stale(() => editState(db, id), () => db.insert(s.cafeMedia).values({ id: 'm1', cafeId: 'k1', r2Key: 'cafes/k1/1.webp', sourceUrl: 'https://x.example/', author: 'Ana', platform: 'site', retrievedAt: NOW }));
    await stale(() => editState(db, id), leave);
  });

  it('offre : sa description et le gérant', async () => {
    const { id } = await createOffer(db, { cafe: 'k1', title: 'Café offert', description: 'Un expresso', cost: '10', stock: '5' }), show = () => offerState(db, id);
    expect(await show()).toMatchObject({ title: 'Café offert', description: 'Un expresso', status: 'active', tenuParSonGerant: false });
    await stale(show, () => updateOffer(db, id, { description: 'Un filtre' }));
    await stale(show, arrive);
    await stale(show, leave);
  });

  it('café, enseigne, photo : ce qui serait écrasé, et le gérant', async () => {
    const show = () => cafeStates(db, ['k1']);
    await stale(show, arrive);
    await confirmPlace(db, 'k1', 'ChIJ_candidate_1');
    expect(await show()).toMatchObject([{ tenuParSonGerant: true, lienGoogle: { id: 'ChIJ_candidate_1', statut: 'confirmed' } }]);
    await stale(show, () => db.update(s.cafes).set({ institutionAt: NOW, institutionReason: 'Ouvert depuis 1950' }).where(eq(s.cafes.id, 'k1')));
    await stale(show, () => db.update(s.cafes).set({ popularSuppressedAt: NOW }).where(eq(s.cafes.id, 'k1')));
    // Renommer l'enseigne d'arrivée touche aussi une adresse qui n'est pas dans la demande.
    await setCafeGroup(db, ['k2'], { slug: 'chaine', name: 'Chaîne' });
    const group = () => groupStates(db, ['k1'], 'chaine');
    expect(await group()).toMatchObject({ enseigneVisee: { nom: 'Chaîne', adresses: ['cafe-2'] } });
    await stale(group, () => setCafeGroup(db, ['k2'], { slug: 'chaine', name: 'Autre nom' }));
    await stale(group, () => setCafeGroup(db, ['k3'], { slug: 'chaine' }));
    await db.insert(s.cafeMedia).values({ id: 'm1', cafeId: 'k1', r2Key: 'cafes/k1/1.webp', sourceUrl: 'https://x.example/', author: 'Ana', platform: 'site', retrievedAt: NOW });
    await stale(() => mediaState(db, 'm1'), leave);
  });

  it('retirer une adresse n’efface que l’enseigne qu’elle quitte, et seulement si elle est vide', async () => {
    const names = async () => (await db.select({ slug: s.cafeGroups.slug }).from(s.cafeGroups)).map((g) => g.slug).sort();
    const { cityId } = (await db.select().from(s.cafes).where(eq(s.cafes.id, 'k1')).get())!;
    await db.insert(s.cafeGroups).values({ id: `${cityId}:vide`, cityId, slug: 'vide', name: 'Vide', createdAt: NOW });
    await setCafeGroup(db, ['k1', 'k2'], { slug: 'chaine', name: 'Chaîne' });
    await setCafeGroup(db, ['k1'], null);
    expect(await names()).toEqual(['chaine', 'vide']);
    await setCafeGroup(db, ['k3'], null); // sans enseigne : rien à effacer
    expect(await names()).toEqual(['chaine', 'vide']);
    await setCafeGroup(db, ['k2'], null);
    expect(await names()).toEqual(['vide']);
  });

  it('revendication et compte : l’accès en place, la raison remplacée, les fiches qui perdraient leur gérant ; jamais d’e-mail', async () => {
    const { id } = await createClaim(db, 'own', 'k1', { role: 'Propriétaire', proEmail: 'pro@cafe.example', proofType: 'phone_callback', proofRef: '+3241234567' }), show = () => claimState(db, id);
    expect(await show()).toMatchObject({ statut: 'pending', tenuParSonGerant: false, accesDeCeMembre: false });
    await stale(show, () => decideClaim(db, OPS_ACTOR, id, 'verified'));
    expect(await show()).toMatchObject({ statut: 'verified', tenuParSonGerant: true, accesDeCeMembre: true });
    expect(await memberState(db, 'own')).toMatchObject({ gere: ['cafe-1'] });
    await stale(() => memberState(db, 'own'), () => decideClaim(db, OPS_ACTOR, id, 'revoked', 'Parti'));
    expect(await show()).toMatchObject({ raison: 'Parti', accesDeCeMembre: false });
    expect(JSON.stringify([await show(), await memberState(db, 'own')])).not.toContain('@');
  });
});
