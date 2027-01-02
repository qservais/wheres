// Une lecture par requête, lancée au plus tôt : la page (ou le middleware) démarre la lecture sans l'attendre, le composant qui en a
// besoin retrouve la même promesse. Les lectures indépendantes partent ainsi ensemble au lieu de s'enchaîner composant après composant
// (une page connectée faisait 10 à 30 allers-retours D1 en file).
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { getDb } from '../db/client';
import { visits } from '../db/schema';
import { villes, type Ville } from '../domain/accueil';
import { avecVille } from './ville';
import { isClaimed } from '../domain/claims';
import { friendsAt } from '../domain/friends';
import { cafeRegulars, hasRanked } from '../domain/leaderboard';
import { listReviews, myReview, tagCounts } from '../domain/reviews';
import { mySecrets } from '../domain/secret-stickers';
import { cafeUserState } from '../domain/collection';
import { balance } from '../domain/woffees';

export function once<T>(locals: App.Locals, key: string, fn: () => Promise<T>): Promise<T> {
  const m = (locals.once ??= new Map<string, Promise<unknown>>());
  let p = m.get(key) as Promise<T> | undefined;
  if (!p) {
    p = fn();
    p.catch(() => {}); // lancée d'avance : l'erreur revient à qui l'attend, pas en rejet non géré
    m.set(key, p);
  }
  return p;
}

/** `<meta name="wc-me">` : le compte de la page, vide pour un invité. null : session illisible, on ne sait pas, et la balise n'est pas émise (docs/api-mobile.md). */
export const accountTag = ({ authDown, user }: App.Locals) => (authDown ? null : user?.id.slice(0, 8) ?? '');

/** En-tête de toutes les pages d'un membre : solde de woffees et stickers secrets pas encore vus. */
export const headerData = (locals: App.Locals) => once(locals, 'header', () => {
  const db = getDb(env), id = locals.user!.id;
  return Promise.all([balance(db, id), mySecrets(db, id).then((s) => s.filter((x) => !x.seen))]);
});

/**
 * Trophée de l'en-tête : le même pour tout le monde, donc gardé 5 min dans l'isolat (la durée des pages publiques) au lieu d'une lecture par page.
 * Une lecture en panne ne fait pas tomber la page : pas de trophée, c'est tout.
 */
let ranked = { at: 0, on: false };
export async function showRanking(): Promise<boolean> {
  if (Date.now() - ranked.at > 300_000) ranked = { at: Date.now(), on: await hasRanked(getDb(env)).catch(() => false) };
  return ranked.on;
}

/** Les villes publiées, pour les liens du pied de page et des fiches : mêmes règles que le trophée. En dev, toujours relues. */
let guide: { at: number; villes: Ville[] } = { at: 0, villes: [] };
export async function villesDuGuide(): Promise<Ville[]> {
  if (!import.meta.env.DEV && Date.now() - guide.at <= 300_000) return guide.villes;
  // Une lecture en panne ne se garde pas : la dernière liste connue sert, et la page suivante relit.
  const lues = await villes(getDb(env)).catch(() => null);
  if (lues) guide = { at: Date.now(), villes: lues };
  return guide.villes;
}
/** L'adresse d'un écran du guide, ouvert sur une ville : nue tant qu'il n'y en a qu'une. */
export const versVille = async (path: string, slug: string) => avecVille(path, slug, (await villesDuGuide()).length > 1);

/** Fiche café : ce que lisent CafeActions, Regulars et Reviews. */
export const cafeData = (locals: App.Locals, cafeId: string) => {
  const db = getDb(env), uid = locals.user?.id;
  return {
    state: () => once(locals, `state:${cafeId}`, async () => (uid ? cafeUserState(db, uid, cafeId) : null)),
    visits: () => once(locals, `visits:${cafeId}`, async () => (uid
      ? db.select({ c: visits.confirmation, retro: visits.retro, on: visits.visitedOn, at: visits.confirmedAt }).from(visits).where(and(eq(visits.userId, uid), eq(visits.cafeId, cafeId))).all()
      : [])),
    claimed: () => once(locals, `claimed:${cafeId}`, () => isClaimed(db, cafeId)),
    friends: () => once(locals, `friends:${cafeId}`, async () => (uid ? friendsAt(db, uid, cafeId) : [])),
    regulars: () => once(locals, `regulars:${cafeId}`, () => cafeRegulars(db, cafeId, { userId: uid, limit: 5 })),
    reviews: () => once(locals, `reviews:${cafeId}`, () => Promise.all([listReviews(db, cafeId, 20, uid), tagCounts(db, cafeId), uid ? myReview(db, uid, cafeId) : null])),
  };
};
