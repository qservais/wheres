// Page d'un membre et classement : ce que lisent les pages du site et l'app (docs/api-mobile.md).
import { eq } from 'drizzle-orm';
import type { SessionUser } from '../auth/auth';
import type { Db } from '../db/client';
import { cities as citiesT, user as users } from '../db/schema';
import { stampPng } from '../lib/city-stamps';
import { civilDay } from '../lib/offers';
import { stickerName } from '../lib/sticker-collection';
import { badgeArtSrc, crownVisual, ownedSticker, partnerStickerOf, stickerPng, stickerSrc } from '../lib/stickers';
import { evaluateBadges } from './badges';
import { listCities } from './cafes';
import { FRIEND_SEES, friendState } from './friends';
import { crownsOf, leaderboard, monthStart, publicProfile, rankOf } from './leaderboard';
import { listBlocked, memberReviews } from './reviews';
import { activeOffers } from './shop';

/** Un profil public, vu par `viewerId` ou un invité. null : privé ou inconnu, même réponse. Les avis d'un membre bloqué par le visiteur restent cachés ici aussi. */
export async function loadMember(db: Db, handle: string, viewerId?: string) {
  const p = await publicProfile(db, handle);
  if (!p) return null;
  const blocked = viewerId ? (await listBlocked(db, viewerId)).some((b) => b.id === p.userId) : false;
  const [rank, evaluation, reviews, cities, crowns] = await Promise.all([rankOf(db, p.userId), evaluateBadges(db, p.userId, new Date(), { award: false }), blocked ? [] : memberReviews(db, p.userId, 20), listCities(db), crownsOf(db, p.userId)]);
  // Une lecture de plus seulement si une couronne est chez un café partenaire ; une offre en rupture reste une offre active.
  const partnerOffers = new Set(crowns.some((c) => partnerStickerOf(c.id)) ? (await activeOffers(db, new Date(), { soldOut: true })).map((o) => o.cafeId) : []);
  const confirmed = p.stamps.filter((s) => s.confirmed);
  const visas = cities
    .map((c) => ({ ...c, n: confirmed.filter((s) => s.citySlug === c.slug).length, done: p.citiesCompleted.includes(c.slug) }))
    .filter((c) => c.n > 0);
  return {
    p, evaluation, reviews, crowns, partnerOffers, confirmed, visas,
    rank: (rank?.rankingOptIn && rank.rank) || null,
    pays: (citySlug: string) => cities.find((c) => c.slug === citySlug)?.countrySlug ?? 'belgique',
  };
}

/** GET /api/members/{pseudo}/ : la page publique du membre, et où en est l'amitié pour qui la lit. */
export async function memberView(db: Db, handle: string, viewer: SessionUser | null) {
  const m = await loadMember(db, handle, viewer?.id);
  if (!m) return null;
  const { p, evaluation: { info } } = m, state = viewer ? await friendState(db, viewer.id, p.userId) : null;
  const url = (c: { slug: string; citySlug: string }) => `/fr/${m.pays(c.citySlug)}/${c.citySlug}/${c.slug}/`;
  const art = (src: string | undefined) => (src ? stickerPng(src) : null);
  return {
    handle: p.handle, rank: m.rank, cafes: p.confirmedCafes, stickerCount: p.badges.length,
    friend: state && { state: state.kind, id: state.kind === 'in' ? state.id : null }, sees: FRIEND_SEES,
    crowns: m.crowns.map((c) => { const { src } = crownVisual(c.id, m.partnerOffers); return { name: c.name, address: c.address, cityName: c.cityName, url: url(c), art: src.includes('/stickers/') ? art(src) : null }; }),
    visas: m.visas.map((c) => ({ slug: c.slug, name: c.nameFr, countryName: c.countryName, cafes: c.n, complete: c.done, stamp: stampPng(c.slug) })),
    stickers: [
      ...p.badges.filter((id) => info[id]).map((id) => ({ id, name: stickerName(info[id]), description: info[id].description, family: info[id].family as string, art: art(badgeArtSrc(id)) })),
      ...p.shopStickers.flatMap((id) => { const s = ownedSticker(id); return s ? [{ id: s.id, name: s.info.name, description: s.info.description, family: s.info.family as string, art: art(stickerSrc(s.art)) }] : []; }),
    ],
    stamps: m.confirmed.map((s) => ({ name: s.name, url: url(s) })),
    reviews: m.reviews.map((r) => ({ id: r.id, body: r.body, month: civilDay(r.createdAt).slice(0, 7), cafe: { name: r.cafeName, url: url({ slug: r.cafeSlug, citySlug: r.citySlug }) } })),
  };
}

/** Le classement : une vue à la fois, « Ce mois-ci » (mois civil de Bruxelles) ou une ville, jamais les deux. */
export async function loadRanking(db: Db, userId: string | undefined, { month, city }: { month: boolean; city: string | null }) {
  const cities = await listCities(db), ville = month ? undefined : cities.find((c) => c.slug === city);
  const cityId = ville ? (await db.select({ id: citiesT.id }).from(citiesT).where(eq(citiesT.slug, ville.slug)).get())?.id : undefined;
  const scope = { cityId, since: month ? monthStart() : undefined };
  const [rows, me] = await Promise.all([leaderboard(db, scope), userId ? rankOf(db, userId, scope) : null]);
  const myHandle = userId ? (await db.select({ h: users.handle }).from(users).where(eq(users.id, userId)).get())?.h ?? null : null;
  // L'écart ne se dit qu'à un participant : hors classement, « passer devant » ne voudrait rien dire.
  return { cities, ville, rows, me, myHandle, next: me?.rankingOptIn ? me.next : null };
}

/** GET /api/leaderboard/ (?periode=mois ou ?ville=). */
export async function rankingView(db: Db, viewer: SessionUser | null, month: boolean, city: string | null) {
  const { cities, ville, rows, me, myHandle, next } = await loadRanking(db, viewer?.id, { month, city });
  return {
    period: month ? 'month' : 'all', city: ville?.slug ?? null, cities: cities.map((c) => ({ slug: c.slug, name: c.nameFr })),
    rows: rows.map((r) => ({ rank: r.rank, handle: r.handle, cafes: r.cafes, woffees: r.woffees, url: r.linked ? `/fr/membres/${r.handle}/` : null, me: r.handle === myHandle })),
    me: me && { rank: me.rank, cafes: me.cafes, woffees: me.woffees, rankingOptIn: me.rankingOptIn, url: me.profilePublic && myHandle ? `/fr/membres/${myHandle}/` : null, next },
  };
}
