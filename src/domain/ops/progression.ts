// Stickers, quêtes, quartiers et notifications, expliqués en discutant. Lecture seule, sauf `attribuer`, que seul
// `wc.ts confirmer stickers-manquants` appelle. Les règles restent dans leur code (badges.ts, quests.ts) ; un sticker secret ne sort jamais d'ici.
import { asc, eq, or, sql } from 'drizzle-orm';
import type { Db } from '../../db/client';
import { cafes, cities, countries, user } from '../../db/schema';
import { local, type Times } from '../../lib/open-status';
import { stickerName } from '../../lib/sticker-collection';
import { badgeArtSrc } from '../../lib/stickers';
import { logAudit, OPS_ACTOR } from '../audit';
import { BADGE_RULES, badgeKind, evaluateBadges, loadGuide, type BadgeEvaluation } from '../badges';
import { OpsError, resolveCafe } from '../cafe-ops';
import { appTimes, LISTED_STATUS, openings, openingTimes, packTimes, quartierSlug } from '../cafes';
import { loadQuest } from '../quests';
import { addDays, isoWeek, todayInBrussels } from '../secret-stickers';
import { WOFFEE_RULES } from '../woffees';
import { need } from './cafes';
import type { Args } from './engine';

/** Identifiant ou e-mail → identifiant. Rien d'autre de la personne n'est lu. Sans membre : un passeport vide. */
async function membre(db: Db, ref: string | undefined): Promise<string> {
  if (ref === undefined) return '';
  const u = await db.select({ id: user.id }).from(user).where(or(eq(user.id, ref), eq(user.email, ref.trim().toLowerCase()))).get();
  if (!u) throw new OpsError('Aucun compte avec cet identifiant ou cette adresse.');
  return u.id;
}
/** Dus : la règle est remplie, le sticker n'est pas encore au passeport. */
const dus = (ev: BadgeEvaluation) => Object.keys(ev.progress).filter((id) => ev.progress[id].target > 0 && ev.progress[id].current >= ev.progress[id].target && !ev.awarded.includes(id));

export async function stickerVoir(db: Db, args: Args, now: Date) {
  const ev = await evaluateBadges(db, await membre(db, args.membre), now, { award: false }), manque = new Set(dus(ev)), held = new Set(ev.awarded);
  const ids = Object.keys(ev.progress).filter((id) => !args.sticker || id === args.sticker || badgeKind(id) === args.sticker);
  if (!ids.length) throw new OpsError('Aucun sticker public de ce nom aujourd’hui. Un sticker secret ne s’explique pas.');
  return {
    regles: BADGE_RULES.version,
    stickers: ids.map((id) => {
      const p = ev.progress[id], i = ev.info[id];
      return { id, nom: stickerName(i), regle: i.description, cible: p.target, atteignable: !i.out, dessin: !!badgeArtSrc(id), ...(args.membre ? { avancement: `${p.current}/${p.target}`, obtenu: held.has(id), aAttribuer: manque.has(id) } : {}) };
    }),
  };
}

export async function villeVoir(db: Db, args: Args, now: Date) {
  const slug = need(args.ville, 'ville'), city = await db.select().from(cities).where(eq(cities.slug, slug)).get();
  if (!city) throw new OpsError(`Ville inconnue : ${slug}`);
  const [list, ev] = await Promise.all([
    db.select({ slug: cafes.slug, quartier: cafes.quartier, status: cafes.status }).from(cafes).where(eq(cafes.cityId, city.id)).orderBy(asc(cafes.slug)),
    evaluateBadges(db, '', now, { award: false }),
  ]);
  const listed = list.filter((c) => (LISTED_STATUS as readonly string[]).includes(c.status)), groups = Map.groupBy(listed.filter((c) => c.quartier), (c) => quartierSlug(c.quartier!));
  return {
    ville: city.nameFr, statut: city.status, cafes: listed.length, sansQuartier: listed.filter((c) => !c.quartier).map((c) => c.slug),
    quartiers: [...groups].map(([q, own]) => { const id = `quartier:${slug}:${q}`; return { id, nom: own[0].quartier, cafes: own.map((c) => c.slug), sticker: !!ev.progress[id], dessin: !!badgeArtSrc(id) }; }).sort((a, b) => b.cafes.length - a.cafes.length || a.id.localeCompare(b.id)),
    stickers: Object.keys(ev.progress).filter((id) => ev.info[id].citySlug === slug && badgeKind(id) !== 'quartier').map((id) => ({ id, cible: ev.progress[id].target })),
  };
}

export async function queteVoir(db: Db, args: Args, now: Date) {
  const q = await loadQuest(db, await membre(db, args.membre), now), semaine = isoWeek(todayInBrussels(now));
  return { semaine, pour: args.membre ? 'ce membre' : 'un passeport vide', quete: q && { texte: q.label, lien: q.href, ...(args.membre ? { reussie: q.done } : {}) }, prime: WOFFEE_RULES.quest };
}

/** `staysOpen` de Cafes.swift, à l'identique : ouvert maintenant et dans une heure, sur ce que l'app reçoit (`appTimes` : un férié sans annonce y est une date sans ouverture). */
function appResteOuvert(t: Times, now: Date) {
  const slots = (day: string) => {
    const x = t.x.filter(([d]) => d === day);
    if (!x.length) return t.h.filter(([w]) => w === (new Date(`${day}T12:00:00Z`).getUTCDay() + 6) % 7).map(([, o, c]) => [o, c]);
    return x.some(([, o]) => o === '') ? [] : x.flatMap(([, o, c]) => (o && c ? [[o, c]] : []));
  };
  return [now, new Date(+now + 3_600_000)].map((at) => local(at, t.tz)).every(({ day, min }) => {
    const at = `${String(Math.floor(min / 60)).padStart(2, '0')}:${String(min % 60).padStart(2, '0')}`;
    return slots(day).some(([o, c]) => o <= at && (at < c || c <= o)) || slots(addDays(day, -1)).some(([o, c]) => c <= o && at < c);
  });
}

/** Ce que l'iPhone reçoit pour un café, et pourquoi il se tairait. Mêmes règles que Cafes.swift (watchList). Personne ne sait d'ici si un téléphone a sonné. */
export async function notificationVoir(db: Db, args: Args, now: Date) {
  const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), o = await openings(db, now);
  const place = (await db.select({ ville: cities.slug, pays: countries.slug, statut: cities.status, timezone: cities.timezone }).from(cities).innerJoin(countries, eq(countries.id, cities.countryId)).where(eq(cities.id, cafe.cityId)).get())!;
  const ici = { ...cafe, timezone: place.timezone, countrySlug: place.pays }, t = o.times(ici), s = o.status(ici), today = local(now, place.timezone).day, demain = addDays(today, 1);
  const recu = packTimes(appTimes((await openingTimes(db, now))(cafe.id), now, place.pays), ici), ouvre = !!t && appResteOuvert(recu, now);
  const muet = [
    ...(cafe.status !== 'published' ? [`café « ${cafe.status} » : seul un café publié est surveillé`] : []), ...(place.statut !== 'published' ? ['ville pas encore publiée'] : []),
    ...(t && !t.h.length && !t.x.length ? ['aucun horaire connu : l’app l’écarte'] : t && !ouvre ? ['fermé en ce moment, ou dans l’heure qui vient'] : []),
  ];
  return {
    cafe: cafe.slug, position: [cafe.lat, cafe.lon], statut: s.text, horairesHabituels: t?.h.length ?? 0, datesParticulieres: t?.x.map(([d]) => d) ?? [], lien: `/fr/${place.pays}/${place.ville}/${cafe.slug}/`, surveillable: !muet.length, muet,
    ...(t && [addDays(today, -1), today, demain].some((d) => recu.x.some(([x]) => x === d) && !t.x.some(([x]) => x === d)) ? { attention: 'Jour férié sans annonce du café : l’app ne compte aucune ouverture ce jour-là ni la nuit qui suit, tant qu’aucune date n’est enregistrée.' } : {}),
  };
}

/** Stickers dus à un membre, ou à tous ceux qui ont une activité. Sortie par sticker, jamais par personne. */
export async function manquants(db: Db, ref: string | undefined, now = new Date()) {
  const members = ref !== undefined ? [await membre(db, ref)] : (await db.all<{ id: string }>(sql`SELECT user_id AS id FROM visits UNION SELECT user_id FROM reviews UNION SELECT user_id FROM user_badges`)).map((r) => r.id).sort();
  const guide = loadGuide(db), stickers: Record<string, number> = {}, qui: string[] = [], paires: string[] = [];
  for (const id of members) {
    const list = dus(await evaluateBadges(db, id, now, { award: false, guide }));
    if (list.length) { qui.push(id); paires.push(`${id}:${list.sort().join(',')}`); }
    for (const b of list) stickers[b] = (stickers[b] ?? 0) + 1;
  }
  const payes = Object.entries(stickers).reduce((n, [id, k]) => n + (BADGE_RULES.noWoffees.includes(badgeKind(id)) ? 0 : k), 0);
  // L'empreinte fait changer le code de confirmation si les membres concernés changent, à totaux égaux. Elle ne désigne personne.
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(paires.join('\n'))));
  return { qui, bilan: { membresExamines: members.length, membresConcernes: qui.length, stickers, woffees: payes * WOFFEE_RULES.badge, empreinte: [...hash.slice(0, 6)].map((b) => b.toString(16).padStart(2, '0')).join(''), ...(qui.length ? { aussi: AUSSI } : {}) } };
}
const AUSSI = 'Un sticker secret déjà mérité peut arriver en même temps : il n’est pas détaillé. Les stickers arrivent sans leur animation d’ouverture.';

/** Les règles existantes, telles qu'à l'ouverture du passeport : rien n'est retiré, rien n'est payé deux fois. Une ligne d'historique par membre servi, sans le nommer : une coupure laisse une trace juste. */
export async function attribuer(db: Db, ref: string | undefined, now = new Date()) {
  const { qui } = await manquants(db, ref, now), guide = loadGuide(db), stickers: Record<string, number> = {};
  let woffees = 0;
  for (const id of qui) {
    const done = await evaluateBadges(db, id, now, { guide });
    if (done.newly.length) await logAudit(db, OPS_ACTOR, 'stickers.award_due', 'stickers', 'dus', { stickers: done.newly, woffees: done.woffees });
    woffees += done.woffees;
    for (const b of done.newly) stickers[b] = (stickers[b] ?? 0) + 1;
  }
  return { membresConcernes: qui.length, stickers, woffees };
}
