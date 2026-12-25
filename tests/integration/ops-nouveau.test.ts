import { reset } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { createClaim } from '../../src/domain/claims';
import { annuler, execute, simulate, type Args } from '../../src/domain/ops/engine';
import { midnight, offres } from '../../src/domain/ops/offres';
import { OPERATIONS } from '../../src/domain/ops/operations';
import { LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => { await reset(); db = await seedWorld(3); });
const op = (name: string) => OPERATIONS.find((o) => o.name === name)!;
const sim = (name: string, args: Args) => simulate(db, op(name), args);
const go = async (name: string, args: Args) => execute(db, op(name), args, { channel: 'mac', code: (await sim(name, args)).code });
const no = (name: string, args: Args, why: RegExp) => expect(sim(name, args)).rejects.toThrow(why);
const manager = async () => { await seedUser(db, 'g'); await db.insert(s.businessManagers).values({ userId: 'g', cafeId: 'k1', grantedAt: NOW }); };

describe('nouveau café', () => {
  const NEW = { ville: 'liege', nom: 'L’Éclair Noir', adresse: 'Rue Neuve 9', cp: '4000', lat: String(LIEGE.lat), lon: String(LIEGE.lon + 0.01), source: 'https://eclair.example/', telephone: '+32 4 222 33 44', instagram: 'https://www.instagram.com/eclairnoir/' };
  it('simuler n’écrit rien ; le brouillon est invisible, hors progression, avec sa source', async () => {
    expect(await sim('cafe creer', NEW)).toMatchObject({ sensible: false, avertissements: ['Sans : quartier, site, facebook, texte.'] });
    expect(await db.$count(s.cafes)).toBe(3);
    await go('cafe creer', NEW);
    expect(await db.select().from(s.cafes).where(eq(s.cafes.slug, 'l-eclair-noir')).get()).toMatchObject({ status: 'draft', cityId: 'lg', tags: [], guidePublishedAt: null, coordsSource: NEW.source });
    expect(await db.$count(s.collectionItems)).toBe(3);
    expect(await db.select().from(s.fieldSources)).toMatchObject([{ field: 'adresse', sourceUrl: NEW.source }]);
    await no('cafe creer', NEW, /déjà pris/);
    await go('cafe horaires', { cafe: 'l-eclair-noir', jours: 'lun-ven 8-18; sam-dim fermé', source: NEW.source });
    expect(await go('cafe statut', { cafe: 'l-eclair-noir', statut: 'published' })).toMatchObject({ applique: true, sensible: true });
    expect(await db.$count(s.collectionItems)).toBe(4);
  });
  it('un doublon possible arrête, par le nom, l’adresse, le téléphone ou le compte ; un voisin prévient seulement', async () => {
    await go('cafe creer', NEW);
    const other = { ...NEW, nom: 'Tout Autre', adresse: 'Quai 1', telephone: undefined, instagram: undefined };
    for (const same of [{ nom: 'Eclair Noir' }, { adresse: 'rue neuve, 9' }, { telephone: '04 222 33 44' }, { instagram: 'https://instagram.com/eclairnoir' }]) await no('cafe creer', { ...other, ...same }, /Doublon possible : l-eclair-noir/);
    expect((await sim('cafe creer', other)).avertissements[0]).toBe('À moins de 50 m : l-eclair-noir.');
    expect(await sim('cafe creer', { ...other, adresse: NEW.adresse, distinct: 'oui' })).toMatchObject({ sensible: true });
  });
  it('noms et comptes trop généraux ne se ressemblent pas ; œ se lit oe', async () => {
    await go('cafe creer', { ...NEW, nom: 'Le Cœur', adresse: '9, rue Neuve', instagram: 'https://www.facebook.com/profile.php?id=1' });
    expect(await db.$count(s.cafes, eq(s.cafes.slug, 'le-coeur'))).toBe(1);
    const other = { ...NEW, nom: 'Café', slug: 'cafe', adresse: 'Quai 1', telephone: undefined, instagram: 'https://www.facebook.com/profile.php?id=2' };
    await sim('cafe creer', other);
    await no('cafe creer', { ...other, nom: 'Le Coeur', slug: 'autre' }, /nom proche/);
    await no('cafe creer', { ...other, adresse: 'Rue Neuve 9' }, /même adresse/);
    await no('cafe creer', { ...other, instagram: 'https://m.facebook.com/profile.php?id=1' }, /compte/);
  });
  it('un nom se corrige librement en brouillon, avec accord une fois affiché ; fermer un brouillon prévient', async () => {
    await go('cafe creer', NEW);
    expect(await sim('cafe champ', { cafe: 'l-eclair-noir', champ: 'nom', valeur: 'Éclair' })).toMatchObject({ sensible: false });
    expect(await sim('cafe champ', { cafe: 'cafe-1', champ: 'nom', valeur: 'Éclair' })).toMatchObject({ sensible: true });
    expect((await sim('cafe statut', { cafe: 'l-eclair-noir', statut: 'closed' })).avertissements).toContain('Ce café n’est pas affiché : ce statut mettrait sa page en ligne, comme fermé.');
    await seedUser(db, 'm');
    await expect(createClaim(db, 'm', 'lg-l-eclair-noir', { role: 'Gérant', proEmail: 'a@b.be', proofType: 'phone_callback', proofRef: '+3241234567' })).rejects.toThrow(/introuvable/);
  });
  it('refuse une position, un quartier ou un contact douteux', async () => {
    await no('cafe creer', { ...NEW, lat: NEW.lon, lon: NEW.lat }, /hors de Liège/);
    await no('cafe creer', { ...NEW, quartier: 'Nulle Part' }, /Quartier inconnu/);
    await no('cafe creer', { ...NEW, site: 'http://x' }, /https/);
    await no('cafe creer', { ...NEW, ville: 'namur' }, /Ville inconnue/);
    await no('cafe creer', { ...NEW, source: undefined }, /source/);
  });
  it('ne s’annule pas : supprimer la fiche emporterait ce que les membres y ont laissé', async () => {
    const { historique } = await go('cafe creer', NEW);
    await expect(simulate(db, annuler, { id: historique })).rejects.toThrow(/ne se supprime pas/);
  });
});

describe('offres', () => {
  const OFFER = { cafe: 'cafe-1', titre: 'Un cookie', prix: '10', stock: '5', debut: '2099-01-01', fin: '2099-01-31' };
  const all = () => db.select().from(s.offers);
  it('les jours sont belges, été comme hiver, et la fin est comprise', () => {
    expect(new Date(midnight('2027-01-15', 'debut')!).toISOString()).toBe('2027-01-14T23:00:00.000Z');
    expect(new Date(midnight('2027-07-15', 'fin', 1)!).toISOString()).toBe('2027-07-15T22:00:00.000Z');
    for (const bad of ['2027-02-30', '15/01/2027', '']) expect(() => midnight(bad, 'fin'), bad).toThrow();
  });
  it('toujours confirmée, jamais doublée, jamais supprimée ; prix et stock hors de portée', async () => {
    await expect(execute(db, op('offre creer'), OFFER, { channel: 'mac' })).rejects.toThrow(/sensible/);
    const { historique } = await go('offre creer', OFFER);
    await no('offre creer', OFFER, /existe déjà/);
    await expect(simulate(db, annuler, { id: historique })).rejects.toThrow(/arrête-la/);
    for (const bad of [{ prix: '0' }, { prix: '1e2' }, { stock: '-1' }, { fin: '2098-01-01' }, { titre: '' }, { statut: 'on' }]) await no('offre creer', { ...OFFER, ...bad }, /./);
    expect(OPERATIONS.filter((o) => o.name.startsWith('offre ') && o.name !== 'offre creer').flatMap((o) => o.options)).toEqual(['offre', 'titre', 'description', 'offre', 'statut']);
    expect(await all()).toHaveLength(1);
  });
  it('corriger et arrêter s’annulent, sans toucher au stock vendu entre-temps', async () => {
    await go('offre creer', { ...OFFER, description: 'Un vrai.' });
    const [{ id }] = await all(), texte = await go('offre corriger', { offre: id, description: '' });
    await db.update(s.offers).set({ stock: 4 });
    expect((await all())[0]).toMatchObject({ title: 'Un cookie', description: null });
    await execute(db, annuler, { id: texte.historique }, { channel: 'mac', code: (await simulate(db, annuler, { id: texte.historique })).code });
    await go('offre statut', { offre: id, statut: 'archived' });
    expect((await all())[0]).toMatchObject({ description: 'Un vrai.', stock: 4, status: 'archived' });
  });
  it('compte les bons sans nommer personne, et prévient d’un gérant', async () => {
    await go('offre creer', OFFER);
    const [{ id }] = await all();
    await manager();
    await db.insert(s.redemptions).values([{ id: 'r1', offerId: id, userId: 'g', code: 'AAAA-AAAA', createdAt: NOW, usedAt: NOW }, { id: 'r2', offerId: id, userId: 'g', code: 'BBBB-BBBB', createdAt: NOW }]);
    const seen = await offres(db, { cafe: 'cafe-1' });
    expect(seen).toMatchObject({ offres: 1, liste: [{ bons: 2, bonsAUtiliser: 1 }] });
    expect(JSON.stringify(seen)).not.toMatch(/"g"|AAAA/);
    expect(await offres(db, { cafe: 'cafe-1' }, new Date('2100-01-01'))).toMatchObject({ liste: [{ bons: 2, bonsAUtiliser: 0 }] });
    await db.insert(s.redemptions).values({ id: 'r3', offerId: id, userId: 'g', code: 'CCCC-CCCC', createdAt: NOW, title: 'Un cookie', expiresAt: new Date('2027-02-01') });
    expect((await offres(db, { cafe: 'cafe-1' }, new Date('2027-01-31'))).liste[0].bonsAUtiliser).toBe(2);
    expect((await offres(db, { cafe: 'cafe-1' }, new Date('2027-02-01'))).liste[0].bonsAUtiliser).toBe(1);
    await db.delete(s.redemptions).where(eq(s.redemptions.id, 'r3'));
    const out = await sim('offre statut', { offre: id, statut: 'archived' });
    expect(out.effets[0]).toContain('encore à utiliser : 1');
    expect(out.avertissements[0]).toContain('gérant');
  });
});
