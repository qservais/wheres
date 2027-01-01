// Écrans d'un membre pour l'app iPhone (docs/api-mobile.md) : Moi, Passeport, Boutique, bon d'un café, À visiter, journal, année, mois, amis, contributions, réglages.
// Lecture seule : rien n'est attribué ni marqué vu, sauf `claimStickers`, une action explicite. Les règles restent dans les fonctions que lisent les pages ; ici, seulement la forme du JSON.
import { and, eq, isNull } from 'drizzle-orm';
import type { SessionUser } from '../auth/auth';
import type { Db } from '../db/client';
import { businessManagers, user as users } from '../db/schema';
import { visitStatus } from '../lib/cafe-status';
import { stampPng } from '../lib/city-stamps';
import { ECLAIREURS } from '../lib/features';
import { t } from '../lib/i18n';
import { bonState, civilDay, lastCivilDay, offerCafe, offerState, offerText } from '../lib/offers';
import { hasPending, reachHref, stickerName, visibleGoals, withinReach } from '../lib/sticker-collection';
import { badgeArtSrc, ownedSticker, partnerStickerOf, stickerPng, stickerSrc } from '../lib/stickers';
import { evaluateBadges, FIRST_STAMP_WOFFEES, type BadgeInfo } from './badges';
import { albumStatus, DRINKS, journalCafes, journalChoices, journalCount, journalPage, listFavorites, loadToVisit, type Drink, type JournalFilters } from './collection';
import { contributionLine, decisionMessage, myContributions } from './contributions';
import { passportDocument } from './document';
import { FRIEND_SEES, friendBoard, friendsAt, friendsHereLine, listFriends, pendingRequests } from './friends';
import { waitingCount } from './gestion';
import { loadJournal, monthStory, shareText } from './manies';
import { cityHint, goalText, loadPassport } from './passport';
import { loadQuest } from './quests';
import { GAIN_NOTE, gainRules, loadReleve } from './releve';
import { mySecrets } from './secret-stickers';
import { loadSettings } from './settings';
import { activeOffers, myRedemptions, myStickers, stickerSections, stickerState } from './shop';
import { loadStreak } from './streak';
import { balance, WOFFEE_RULES } from './woffees';
import { loadYear, yearStory } from './year';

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
    name: m.displayName, initial: m.initial, headerInitial: (me.publicName || me.name || '').trim()[0]?.toUpperCase() ?? null, image: me.image ?? null, woffees,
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
      progress: c.ref ? { ...c.ref, hint: cityHint(c.ref) } : null, firstDay: c.first ? passage(c.first).day : null, stamp: stampPng(c.slug),
    })),
    recent: pp.history.filter((v) => v.retro !== 'unknown').slice(0, 5).map((v) => ({ ...passage(v), cafe: place(v) })),
    stickers: [
      ...pp.mine.map((b) => ({ ...badgeView(b.badgeId, info), at: new Date(b.awardedAt) })),
      ...pp.shopMine.map((b) => { const s = ownedSticker(b.stickerId)!; return { id: s.id, name: s.info.name, description: s.info.description, family: s.info.family as string, art: png(stickerSrc(s.art)), seen: true, at: new Date(b.createdAt) }; }),
      // Sticker secret : seulement une fois obtenu. `seen` faux : sa révélation reste à jouer. Son image ne sort que pour qui l'a.
      ...secrets.map((s) => ({ id: s.id as string, name: s.label ?? s.name, description: s.explanation ?? s.message, family: 'secret', art: `/api/me/secrets/${s.id}.png`, seen: s.seen, at: new Date(s.awardedAt) })),
    ].sort((a, b) => +b.at - +a.at).map(({ at, ...s }) => ({ ...s, awardedOn: civilDay(at) })),
    goals: visibleGoals(pp).map((id) => ({ id, name: stickerName(info[id]), description: info[id].description, family: info[id].family, art: png(badgeArtSrc(id)), ...progress[id], href: reachHref(id, info[id], 'fr', pp.countryOf).href })),
    next: reach ? { id: reach.id, text: goalText(reach.id, info[reach.id], reach.p.target - reach.p.current) } : null,
    streak: { weeks: streak.current, best: streak.best, joker: streak.joker, thisWeek: streak.thisWeek > 0 },
    quest: quest && { label: quest.label, href: quest.href, cta: quest.cta, done: quest.done, woffees: WOFFEE_RULES.quest },
  };
}

/** Un bon sans son code : le code ne sort que sur le bon lui-même, à `url` ou par `bonDetail`. */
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
    woffees: solde, rules: gainRules().map(([woffees, label]) => ({ woffees, label })), rulesNote: GAIN_NOTE,
    // La phrase de « Comment ça marche » (HowItWorks.astro), avec les woffees expliqués : l'app n'écrit ni le montant ni la règle.
    firstStamp: { woffees: FIRST_STAMP_WOFFEES, line: `Ton premier tampon confirmé sur place rapporte ${FIRST_STAMP_WOFFEES}\u00A0woffees, les points de la maison.` },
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

/** Un bon à présenter : la seule lecture qui porte un code, pour son membre et tant qu'il est à utiliser. */
export async function bonDetail(db: Db, me: SessionUser, id: string, now = new Date()) {
  const r = (await myRedemptions(db, me.id)).find((b) => b.id === id);
  return { bon: r ? { ...bonView(r, now), description: r.description && offerText(r.description), gotOn: civilDay(r.createdAt), code: bonState(r, now) === 'active' ? r.code : null } : null };
}

/** À visiter, dans l'ordre de la page. Photo, horaires et position : déjà dans /api/cafes.json, par `id` ; un café fermé pour de bon n'y est plus. */
export async function toVisitView(db: Db, me: SessionUser) {
  const { todo, done, statuses } = await loadToVisit(db, me.id);
  const row = (f: (typeof todo)[number]) => ({ ...place(f), address: f.cafeAddress, cafeStatus: f.cafeStatus, status: statuses.get(f.cafeId)! });
  return { toVisit: todo.map(row), visited: done.map(row) };
}

type StickerView = { id: string; name: string; description: string; family: string; art: string | null; seen: boolean };
/** Un sticker de règle, au dessin PNG de la planche. */
const badgeView = (id: string, info: Record<string, BadgeInfo>): StickerView => ({ id, name: stickerName(info[id]), description: info[id].description, family: info[id].family, art: png(badgeArtSrc(id)), seen: true });

/**
 * Le journal du membre : le seul endroit où sortent ses notes et ses photos, pour lui seul. Sans café précis, la première tranche porte aussi
 * de quoi filtrer et « Mes cafés » (`cafes`), comme la page.
 */
export async function journalView(db: Db, me: SessionUser, f: JournalFilters, after = '') {
  const [page, total, mine, here] = await Promise.all([journalPage(db, me.id, f, { after }), journalCount(db, me.id, f), f.cafe || after ? null : journalCafes(db, me.id),
    f.cafe && !after ? friendsAt(db, me.id, f.cafe) : null]);
  const { villes, annees } = journalChoices(mine ?? []);
  return {
    total, next: page.next,
    // La phrase de la fiche du site (FriendsHere.astro), toute faite : l'app ne compte ni ne nomme personne. Première tranche d'un café seulement.
    ...(here && { friendsHere: friendsHereLine(here) }),
    passages: page.visits.map((v) => ({ ...passage(v), cafe: place(v), note: v.notePrivate, photo: v.photoR2Key ? `/api/visits/${v.id}/photo/` : null })),
    ...(mine && {
      filters: { cities: villes.map(([id, name]) => ({ id, name })), years: annees, statuses: ['confirmed', 'declared', 'souvenir'] },
      cafes: mine.map((c) => ({ ...place(c), quartier: c.quartier, cafeStatus: c.cafeStatus, passages: c.n, lastDay: c.last, status: albumStatus(c) })),
    }),
  };
}

export async function yearView(db: Db, me: SessionUser) {
  const y = await loadYear(db, me.id);
  const info = y.stickers.length ? (await evaluateBadges(db, me.id, new Date(), { award: false })).info : {}, stickers = y.stickers.filter((id) => info[id]);
  const { screens, shareText } = yearStory(y, stickers.length + y.secrets);
  return {
    year: y.year, passages: y.visits, shareText, quartiers: y.quartiers, stickers: stickers.map((id) => badgeView(id, info)),
    screens: screens.map(({ id, title, n, name, unit, note, recap }) => ({ id, title, value: n ?? null, name: name ?? null, unit, note: note ?? null, recap: recap ?? null })),
  };
}

/** « Mes petites manies ». `off` : coupées sur cet appareil (cookie), rien n'est lu. */
export async function monthView(db: Db, me: SessionUser, { asked, off, now }: { asked: string | null; off: boolean; now: Date }) {
  if (off) return { off };
  const s = monthStory(await loadJournal(db, me.id), asked, now);
  return {
    off, month: s.month, label: s.label, current: s.month === s.cur, previous: s.prev ?? null, next: s.next ?? null, passages: s.m.passages,
    figures: s.figures.map(([value, unit]) => ({ value, unit })), lines: s.lines.map((l) => ({ id: l.id, title: l.t, name: l.v, note: l.d })),
    shareText: s.m.passages ? shareText(s.m) : null,
  };
}

/** Couverture et feuillet d'identité. */
export async function documentView(db: Db, me: SessionUser) {
  const [pp, pub] = await Promise.all([loadPassport(db, me.id), db.select({ handle: users.handle }).from(users).where(eq(users.id, me.id)).get()]);
  const d = passportDocument(me, pp.history);
  return { handle: pub?.handle ?? null, given: d.given || null, surname: d.surname || null, signature: d.holder, city: d.homeCity ?? null, memberNo: d.memberNo, stickers: pp.ownedCount, image: me.image ?? null, since: civilDay(new Date(me.createdAt)), mrz: d.mrz };
}

/** Des stickers qui viennent d'être attribués, nommés et dessinés pour l'annonce. */
export async function newStickersView(db: Db, userId: string, ids: string[]): Promise<StickerView[]> {
  if (!ids.length) return [];
  const { info } = await evaluateBadges(db, userId, new Date(), { award: false });
  return ids.filter((id) => info[id]).map((id) => badgeView(id, info));
}

/** Attribue ce qui est déjà mérité, exactement comme le passeport du site à son ouverture (`loadPassport`, `award`). Rejouée, elle ne donne ni n'annonce rien de plus. */
export async function claimStickers(db: Db, me: SessionUser) {
  const { newly, info } = await loadPassport(db, me.id, { award: true });
  return { stickers: newly.map((id) => badgeView(id, info)), woffees: await balance(db, me.id) };
}

export async function releveView(db: Db, me: SessionUser) {
  const { releve, solde } = await loadReleve(db, me.id);
  return { woffees: solde, entries: releve.map((e) => ({ day: civilDay(e.createdAt), label: e.label, amount: e.amount, balance: e.solde })) };
}

const profileUrl = (handle: string | null | undefined, open: boolean | undefined) => (handle && open ? `/fr/membres/${handle}/` : null);

/** Mes amis, tels que la page les montre : une demande envoyée ne dit pas si le pseudo existe, un ami qui cache ses passages n'a ni nombre ni café. */
export async function friendsView(db: Db, me: SessionUser) {
  const [{ pub }, { incoming, outgoing, friends }, board] = await Promise.all([loadSettings(db, me.id), listFriends(db, me.id), friendBoard(db, me.id)]);
  const who = (r: { id: string; handle: string | null; linked: boolean }) => ({ id: r.id, name: r.handle ?? 'Membre sans pseudo', url: profileUrl(r.handle, r.linked) });
  return {
    handle: pub?.handle ?? null, shareUrl: profileUrl(pub?.handle, pub?.profilePublic), hidesVisits: !!pub?.friendsHideVisits, sees: FRIEND_SEES,
    incoming: incoming.map(who), outgoing: outgoing.map((r) => ({ id: r.id, name: r.handle })),
    friends: friends.map((r) => ({ ...who(r), cafes: r.hides ? null : r.cafes, last: r.last.map((x) => ({ name: x.name, url: `/fr${x.href}`, week: x.week })) })),
    board: friends.length && !pub?.friendsHideVisits ? board.map((r) => ({ rank: r.rank, name: r.handle, cafes: r.cafes, me: r.handle === pub?.handle })) : [],
  };
}

export async function contributionsView(db: Db, me: SessionUser) {
  const rows = ECLAIREURS ? await myContributions(db, me.id) : [];
  return { contributions: rows.map((c) => {
    const { name, linked, open } = contributionLine(c);
    return {
      id: c.id, day: civilDay(c.createdAt), name, url: linked ? `/fr/${c.country}/${c.citySlug}/${c.cafeSlug}/` : null,
      kind: c.kind, kindLabel: t('fr', `contrib.kind.${c.kind}`), status: c.status, statusLabel: t('fr', `contrib.status.${c.status}`), message: decisionMessage(c), canWithdraw: open,
    };
  }) };
}

/** Réglages. `device` : ceux de l'appareil, dans des cookies que la route a lus. */
export async function settingsView(db: Db, me: SessionUser, device: { dhab: boolean; dhabSince: string | null; manies: boolean; pres: boolean }) {
  const { pub, blocked } = await loadSettings(db, me.id);
  return {
    email: me.email, handle: pub?.handle ?? null, publicName: pub?.publicName ?? null, lang: pub?.lang ?? 'fr', profileUrl: profileUrl(pub?.handle, pub?.profilePublic),
    profilePublic: !!pub?.profilePublic, rankingOptIn: !!pub?.rankingOptIn, friendsHideVisits: !!pub?.friendsHideVisits, emailRecap: !!pub?.emailRecap, visitQuestions: !pub?.hideQuestions,
    device, blocked: blocked.map((b) => ({ id: b.id, name: b.name, since: civilDay(b.createdAt) })),
  };
}
