// Écrans d'un membre pour l'app iPhone (docs/api-mobile.md) : Moi, Passeport, Boutique, bon d'un café, À visiter, journal d'un café.
// Lecture seule : rien n'est attribué ni marqué vu. Les règles restent dans les fonctions que lisent les pages ; ici, seulement la forme du JSON.
import { and, eq, isNull } from 'drizzle-orm';
import type { SessionUser } from '../auth/auth';
import type { Db } from '../db/client';
import { businessManagers, user as users } from '../db/schema';
import { visitStatus } from '../lib/cafe-status';
import { bonState, civilDay, lastCivilDay, offerCafe, offerState, offerText } from '../lib/offers';
import { hasPending, reachHref, stickerName, visibleGoals, withinReach } from '../lib/sticker-collection';
import { badgeArtSrc, ownedSticker, partnerStickerOf, stickerPng, stickerSrc } from '../lib/stickers';
import { DRINKS, journalCount, journalPage, listFavorites, loadToVisit, type Drink } from './collection';
import { pendingRequests } from './friends';
import { waitingCount } from './gestion';
import { cityHint, goalText, loadPassport } from './passport';
import { loadQuest } from './quests';
import { mySecrets } from './secret-stickers';
import { activeOffers, myRedemptions, myStickers, stickerSections, stickerState } from './shop';
import { loadStreak } from './streak';
import { balance, WOFFEE_RULES } from './woffees';

/** Ce que Moi sait du membre, pour la page et pour l'app. */
export async function loadMe(db: Db, me: SessionUser) {
  const admin = me.role === 'admin';
  const [pp, pub, favs, manages, asks, waiting] = await Promise.all([
    loadPassport(db, me.id),
    db.select({ handle: users.handle, profilePublic: users.profilePublic, rankingOptIn: users.rankingOptIn }).from(users).where(eq(users.id, me.id)).get(),
    listFavorites(db, me.id),
    db.select({ c: businessManagers.cafeId }).from(businessManagers).where(and(eq(businessManagers.userId, me.id), isNull(businessManagers.revokedAt))).limit(1).get(),
    pendingRequests(db, me.id),
    admin ? waitingCount(db) : 0,
  ]);
  const visited = new Set(pp.history.map((v) => v.cafeId));
  const displayName = pub?.handle ? `@${pub.handle}` : me.publicName || me.name || me.email.split('@')[0] || ''; // lien magique : le nom est une chaîne vide, pas null
  return {
    admin, pp, pub, manages: !!manages, asks, waiting, displayName,
    toVisit: favs.filter((f) => !visited.has(f.cafeId)).length,
    initial: displayName.replace(/^@/, '').trim().charAt(0).toLocaleUpperCase('fr'),
  };
}

export async function meView(db: Db, me: SessionUser) {
  const [m, woffees] = await Promise.all([loadMe(db, me), balance(db, me.id)]);
  return {
    name: m.displayName, initial: m.initial, image: me.image ?? null, woffees,
    profileUrl: m.pub?.profilePublic && m.pub.handle ? `/fr/membres/${m.pub.handle}/` : null,
    manager: m.manages, admin: m.admin,
    counts: { passages: m.pp.history.length, cafes: m.pp.cafeCount, stickers: m.pp.ownedCount, toVisit: m.toVisit, friendRequests: m.asks, gestion: m.waiting },
  };
}

type Place = { cafeId: string; cafeSlug: string; cafeName: string; citySlug: string; cityName: string; countrySlug: string };
const place = (p: Place) => ({ id: p.cafeId, slug: p.cafeSlug, name: p.cafeName, citySlug: p.citySlug, cityName: p.cityName, countrySlug: p.countrySlug });
/** Un passage, sans sa note : `day` suit sa précision (AAAA-MM-JJ, AAAA-MM, ou null sans date). */
const passage = (v: { id: string; visitedOn: string; confirmation: string; retro: string | null; drink: string | null }) => ({
  id: v.id, day: v.retro === 'unknown' ? null : v.retro === 'month' ? v.visitedOn.slice(0, 7) : v.visitedOn, status: visitStatus(v), drink: v.drink && DRINKS[v.drink as Drink],
});
const png = (src: string | undefined) => (src ? stickerPng(src) : null);

export async function passportView(db: Db, me: SessionUser) {
  const [pp, streak, quest, secrets, woffees] = await Promise.all([loadPassport(db, me.id), loadStreak(db, me.id), loadQuest(db, me.id), mySecrets(db, me.id, 'fr'), balance(db, me.id)]);
  const { info, progress } = pp, reach = withinReach(progress, info, pp.heldIds, pp.publishedCities);
  return {
    woffees, counts: { cafes: pp.cafeCount, cities: pp.cityCount, stickers: pp.ownedCount + secrets.length },
    pending: hasPending(pp),
    activeCity: pp.active?.slug ?? null,
    cities: pp.carnet.filter((c) => c.ref || c.discovered).map((c) => ({
      slug: c.slug, name: c.name, countrySlug: c.countrySlug, cafes: c.cafes.size, discovered: c.discovered, complete: c.complete,
      progress: c.ref ? { ...c.ref, hint: cityHint(c.ref) } : null, firstDay: c.first ? passage(c.first).day : null,
    })),
    recent: pp.history.filter((v) => v.retro !== 'unknown').slice(0, 5).map((v) => ({ ...passage(v), cafe: place(v) })),
    stickers: [
      ...pp.mine.map((b) => ({ id: b.badgeId, name: stickerName(info[b.badgeId]), description: info[b.badgeId].description, family: info[b.badgeId].family as string, art: png(badgeArtSrc(b.badgeId)), seen: true, at: new Date(b.awardedAt) })),
      ...pp.shopMine.map((b) => { const s = ownedSticker(b.stickerId)!; return { id: s.id, name: s.info.name, description: s.info.description, family: s.info.family as string, art: png(stickerSrc(s.art)), seen: true, at: new Date(b.createdAt) }; }),
      // Sticker secret : seulement une fois obtenu. `seen` faux : sa révélation reste à jouer. Son dessin n'existe qu'en SVG.
      ...secrets.map((s) => ({ id: s.id as string, name: s.label ?? s.name, description: s.explanation ?? s.message, family: 'secret', art: `/api/scc/${s.id}.svg`, seen: s.seen, at: new Date(s.awardedAt) })),
    ].sort((a, b) => +b.at - +a.at).map(({ at, ...s }) => ({ ...s, awardedOn: civilDay(at) })),
    goals: visibleGoals(pp).map((id) => ({ id, name: stickerName(info[id]), description: info[id].description, family: info[id].family, art: png(badgeArtSrc(id)), ...progress[id], href: reachHref(id, info[id], 'fr', pp.countryOf).href })),
    next: reach ? { id: reach.id, text: goalText(reach.id, info[reach.id], reach.p.target - reach.p.current) } : null,
    streak: { weeks: streak.current, best: streak.best, joker: streak.joker, thisWeek: streak.thisWeek > 0 },
    quest: quest && { label: quest.label, href: quest.href, cta: quest.cta, done: quest.done, woffees: WOFFEE_RULES.quest },
  };
}

/** Un bon sans son code : le code ne sort que sur le bon lui-même, à `url`. */
const bonView = (r: Awaited<ReturnType<typeof myRedemptions>>[number], now: Date) => ({
  id: r.id, offerId: r.offerId, title: offerText(r.title), state: bonState(r, now), counter: r.counter,
  lastDay: lastCivilDay(r.endsAt), usedOn: r.usedAt && civilDay(r.usedAt),
  cafe: { id: r.cafeId, slug: r.cafeSlug, name: offerCafe(r.cafeName), address: r.cafeAddress, citySlug: r.citySlug },
  url: `/fr/passport/portefeuille/#bon-${r.id}`,
});

/** Catalogue lisible sans compte (`me` null) : mêmes offres et mêmes stickers, sans solde ni bon. */
export async function shopView(db: Db, me: SessionUser | null, now = new Date()) {
  const [offers, solde, mine, owned] = await Promise.all([activeOffers(db, now, { soldOut: true }), me ? balance(db, me.id) : null, me ? myRedemptions(db, me.id) : [], me ? myStickers(db, me.id) : []]);
  const ownedIds = new Set(owned.map((o) => o.stickerId)), bons = mine.map((r) => bonView(r, now));
  return {
    woffees: solde,
    bons: [...bons.filter((b) => b.state === 'active'), ...bons.filter((b) => b.state !== 'active')],
    sections: stickerSections().map((s) => ({ id: s.id, title: s.text, intro: s.intro, items: s.items.map((x) => ({
      id: x.id, name: x.name, line: x.line ?? null, price: x.price, art: png(stickerSrc(x)), requires: x.requires?.name ?? null, ...stickerState(x, ownedIds, solde),
    })) })),
    offers: offers.map((o) => {
      const { state, missing, again, bons: held } = offerState(o, mine, solde, now), sticker = partnerStickerOf(o.cafeId);
      return {
        id: o.id, title: offerText(o.title), description: o.description && offerText(o.description), price: o.cost, stock: o.stock, lastDay: lastCivilDay(o.endsAt),
        validityDays: o.validityDays, cooldownDays: o.cooldownDays, once: o.once, state, missing, againOn: again instanceof Date ? civilDay(again) : null, bons: held.map((b) => b.id),
        sticker: sticker ? { name: sticker.name, art: png(stickerSrc(sticker)), owned: ownedIds.has(sticker.id) } : null,
        cafe: { id: o.cafeId, slug: o.cafeSlug, name: offerCafe(o.cafeName), address: o.cafeAddress, citySlug: o.citySlug },
      };
    }),
  };
}

/** « Présenter mon bon » : le bon encore utilisable à cette adresse qui finit le plus tôt, et combien il y en a. */
export async function cafeBon(db: Db, me: SessionUser, cafeId: string, now = new Date()) {
  const bons = (await myRedemptions(db, me.id)).filter((r) => r.cafeId === cafeId && bonState(r, now) === 'active')
    .sort((a, b) => (a.endsAt ? +a.endsAt : Infinity) - (b.endsAt ? +b.endsAt : Infinity) || +a.createdAt - +b.createdAt);
  return { count: bons.length, bon: bons.length ? bonView(bons[0], now) : null };
}

/** À visiter, dans l'ordre de la page. Photo, horaires et position : déjà dans /api/cafes.json, par `id` ; un café fermé pour de bon n'y est plus. */
export async function toVisitView(db: Db, me: SessionUser) {
  const { todo, done, statuses } = await loadToVisit(db, me.id);
  const row = (f: (typeof todo)[number]) => ({ ...place(f), address: f.cafeAddress, cafeStatus: f.cafeStatus, status: statuses.get(f.cafeId)! });
  return { toVisit: todo.map(row), visited: done.map(row) };
}

/** Le journal du membre dans un café : le seul endroit où sortent sa note et sa photo, pour lui seul. */
export async function cafeJournal(db: Db, me: SessionUser, cafeId: string, after = '') {
  const f = { ville: '', statut: '', annee: '', cafe: cafeId };
  const [page, total] = await Promise.all([journalPage(db, me.id, f, { after }), journalCount(db, me.id, f)]);
  return { total, passages: page.visits.map((v) => ({ ...passage(v), note: v.notePrivate, photo: v.photoR2Key ? `/api/visits/${v.id}/photo/` : null })), next: page.next };
}
