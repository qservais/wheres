// Contrôle qualité du guide : ce qui trompe un visiteur, bloque un membre ou manque à une fiche. Lecture seule, aucun membre nommé.
import { BRUXELLES, isZone } from '../../lib/heure-ville';
import { BELGIQUE, feries } from '../../lib/jours-feries';
import { and, eq, gt, inArray, isNull, or, sql } from 'drizzle-orm';
import type { Db } from '../../db/client';
import { auditLog, businessClaims, cafeGroupMembers, cafeMedia, cafes, cities, collectionItems, collections, contributions, countries, editRequests, fieldSources, offers, openingExceptions, openingHours, redemptions, userBadges } from '../../db/schema';
import { haversineMeters } from '../../lib/geo';
import { badgeArtSrc } from '../../lib/stickers';
import { BADGE_RULES, badgeKind } from '../badges';
import { OpsError } from '../cafe-ops';
import { LISTED_STATUS, quartierSlug } from '../cafes';
import { checkSlots } from '../claims';
import { toReopen } from '../contribution-review';
import { OPEN_STATUS } from '../contributions';
import { listReports } from '../reviews';
import { addDays, todayInBrussels } from '../secret-stickers';
import { need } from './cafes';
import type { Args, Operation } from './engine';
import { CITY_RADIUS_M } from './fiches';
import { HOURS_OLD_DAYS } from './limits';
import { twins } from './nouveau';

/** L'ordre validé par Quentin : tromper, faire attendre, bloquer la progression, incomplet, améliorer. */
export const RANGS = ['trompe un visiteur', 'quelqu’un attend', 'bloque la progression', 'fiche incomplète', 'amélioration'] as const;
export interface Anomalie {
  /** Stable d'une semaine à l'autre : sert à ignorer et à comparer. */
  cle: string; type: string; rang: 1 | 2 | 3 | 4 | 5;
  /** Ce qui a été lu. Une anomalie ignorée revient si cela change. */
  preuve: string; cafe?: string;
}
/** Un type d'anomalie : la phrase à dire pour le régler, et l'effort par élément, en minutes. */
export const TYPES: Record<string, { quoi: string; faire: string; minutes: number }> = {
  reouverture: { quoi: 'fermeture temporaire terminée', faire: 'Vérifie si ces cafés ont rouvert', minutes: 5 },
  'horaires-impossibles': { quoi: 'horaires incohérents', faire: 'Corrige les horaires de ces cafés', minutes: 5 },
  fuseau: { quoi: 'ville sans fuseau horaire à elle', faire: 'Règle le fuseau de cette ville', minutes: 2 },
  'offre-cafe-ferme': { quoi: 'offre active dans un café fermé', faire: 'Arrête ces offres', minutes: 3 },
  ferie: { quoi: 'jour férié proche sans information', faire: 'Cherche les horaires de ce jour férié', minutes: 3 },
  contribution: { quoi: 'proposition à traiter', faire: 'Montre-moi les propositions en attente', minutes: 5 },
  revendication: { quoi: 'revendication à décider', faire: 'Montre-moi les revendications en attente', minutes: 10 },
  'demande-gerant': { quoi: 'demande de gérant à décider', faire: 'Montre-moi les demandes des gérants', minutes: 5 },
  signalement: { quoi: 'avis signalé', faire: 'Montre-moi les avis signalés', minutes: 5 },
  selection: { quoi: 'progression de la ville différente du guide', faire: 'Corrige la sélection de la ville', minutes: 10 },
  'quartier-sans-dessin': { quoi: 'quartier sans dessin de sticker', faire: 'Prépare le dessin de ce quartier', minutes: 60 },
  'sticker-inconnu': { quoi: 'sticker obtenu mais inconnu du code', faire: 'Explique ces stickers inconnus', minutes: 30 },
  'horaires-absents': { quoi: 'aucun horaire', faire: 'Complète les horaires de ces cafés', minutes: 5 },
  'horaires-anciens': { quoi: `horaires relevés il y a plus de ${HOURS_OLD_DAYS} jours`, faire: 'Revérifie les horaires de ces cafés', minutes: 3 },
  'sans-photo': { quoi: 'aucune photo', faire: 'Trouve une photo pour ces cafés', minutes: 10 },
  'photo-incomplete': { quoi: 'crédit ou description manquant', faire: 'Complète le crédit de ces photos', minutes: 2 },
  'sans-texte': { quoi: 'aucun texte', faire: 'Propose un texte pour ces cafés', minutes: 5 },
  'sans-quartier': { quoi: 'aucun quartier', faire: 'Propose le quartier de ces cafés', minutes: 3 },
  'sans-contact': { quoi: 'ni site, ni réseau, ni téléphone', faire: 'Cherche le contact de ces cafés', minutes: 5 },
  'sans-source': { quoi: 'aucune source notée', faire: 'Vérifie ces fiches et note leur source', minutes: 5 },
  position: { quoi: 'position hors de la ville', faire: 'Corrige la position de ces cafés', minutes: 5 },
  'code-postal': { quoi: 'code postal absent ou illisible', faire: 'Corrige le code postal de ces cafés', minutes: 2 },
  doublon: { quoi: 'deux fiches qui se ressemblent', faire: 'Compare ces fiches', minutes: 5 },
  brouillon: { quoi: 'brouillon de plus de 14 jours', faire: 'Reprends ces brouillons', minutes: 15 },
  'offre-finie': { quoi: 'offre terminée ou épuisée, encore active', faire: 'Arrête ces offres', minutes: 2 },
  lien: { quoi: 'lien qui ne répond plus', faire: 'Corrige ces liens', minutes: 3 },
  fichier: { quoi: 'photo ou taille absente du stockage', faire: 'Répare ces photos', minutes: 5 },
};

const DAY = 86_400_000, BROUILLON_JOURS = 14, FERIE_JOURS = 14;

/** Toutes les anomalies lisibles dans la base, sans tenir compte de celles que Quentin a acceptées. */
export async function anomalies(db: Db, now: Date): Promise<Anomalie[]> {
  const today = todayInBrussels(now), out: Anomalie[] = [], add = (type: keyof typeof TYPES & string, rang: Anomalie['rang'], id: string, preuve: string, cafe?: string) => out.push({ cle: `${type}:${id}`, type, rang, preuve, ...(cafe ? { cafe } : {}) });
  const [list, towns, hours, dates, photos, sources, groups, deals, refs, items, badges, reopen] = await Promise.all([
    db.select().from(cafes).orderBy(cafes.slug), db.select().from(cities), db.select().from(openingHours), db.select({ cafeId: openingExceptions.cafeId, date: openingExceptions.date }).from(openingExceptions).where(eq(openingExceptions.status, 'approved')),
    db.select().from(cafeMedia).where(eq(cafeMedia.status, 'active')), db.selectDistinct({ cafeId: fieldSources.cafeId }).from(fieldSources), db.select().from(cafeGroupMembers), db.select().from(offers).where(eq(offers.status, 'active')),
    db.select().from(collections).where(eq(collections.kind, 'city_reference')), db.select().from(collectionItems), db.selectDistinct({ id: userBadges.badgeId }).from(userBadges), toReopen(db, today),
  ]);
  const of = <T extends { cafeId: string }>(rows: T[]) => Map.groupBy(rows, (r) => r.cafeId), hoursOf = of(hours), photosOf = of(photos), sourced = new Set(sources.map((s) => s.cafeId)), groupOf = new Map(groups.map((g) => [g.cafeId, g.groupId]));
  const listed = list.filter((c) => (LISTED_STATUS as readonly string[]).includes(c.status)), open = listed.filter((c) => c.status === 'published');

  // Le fuseau de Bruxelles est la valeur par défaut : hors de Belgique, il a été oublié, et un nom mal écrit retombe dessus.
  const pays = await db.select({ id: countries.id, slug: countries.slug }).from(countries);
  for (const v of towns) if (!isZone(v.timezone) || (v.timezone === BRUXELLES && pays.find((p) => p.id === v.countryId)?.slug !== BELGIQUE)) add('fuseau', 1, v.slug, v.timezone);

  for (const r of reopen) add('reouverture', 1, r.cafe, `annoncée jusqu’au ${r.fin}`, r.cafe);
  for (const c of listed) {
    const h = hoursOf.get(c.id) ?? [], p = photosOf.get(c.id) ?? [], city = towns.find((t) => t.id === c.cityId)!;
    if (!h.length) add('horaires-absents', 4, c.slug, 'aucun', c.slug);
    else {
      try { checkSlots(h.map(({ weekday, opens, closes }) => ({ weekday, opens, closes }))); } catch (e) { add('horaires-impossibles', 1, c.slug, `${e instanceof Error ? e.message : 'illisibles'} (${h.map((x) => `${x.weekday} ${x.opens}-${x.closes}`).sort().join(', ')})`, c.slug); }
      // Le plus ancien relevé compte : un seul jour revérifié ne rajeunit pas la semaine.
      const oldest = Math.min(...h.map((x) => +x.verifiedAt));
      if ((+now - oldest) / DAY > HOURS_OLD_DAYS) add('horaires-anciens', 4, c.slug, `relevés le ${new Date(oldest).toISOString().slice(0, 10)}`, c.slug);
    }
    if (!p.length) add('sans-photo', 4, c.slug, 'aucune', c.slug);
    for (const m of p) if (!m.author.trim() || !m.altFr?.trim()) add('photo-incomplete', 4, m.id, !m.author.trim() ? 'crédit' : 'description', c.slug);
    if (!c.editorialFr?.trim()) add('sans-texte', 4, c.slug, 'aucun', c.slug);
    if (!c.quartier) add('sans-quartier', 4, c.slug, 'aucun', c.slug);
    if (!c.website && !c.instagram && !c.facebook && !c.phone) add('sans-contact', 4, c.slug, 'aucun', c.slug);
    if (!sourced.has(c.id)) add('sans-source', 4, c.slug, 'aucune', c.slug);
    if (haversineMeters(city, c) > CITY_RADIUS_M) add('position', 1, c.slug, `${c.lat}, ${c.lon}`, c.slug);
    if (!/^\d{4,5}$/.test(c.postalCode ?? '')) add('code-postal', 4, c.slug, c.postalCode ?? 'absent', c.slug);
    // Deux adresses d'une même marque, déjà regroupées, ne sont pas un doublon. Une paire n'est signalée qu'une fois.
    const others = listed.filter((o) => o.cityId === c.cityId && o.slug > c.slug && !(groupOf.has(c.id) && groupOf.get(c.id) === groupOf.get(o.id)));
    for (const t of twins(others, { name: c.name, address: c.address, phone: c.phone, links: [c.website, c.instagram, c.facebook] })) add('doublon', 5, `${c.slug}+${t.split(' ')[0]}`, t, c.slug);
  }
  for (const c of list) if (c.status === 'draft' && +now - +c.createdAt > BROUILLON_JOURS * DAY) add('brouillon', 5, c.slug, `créé le ${c.createdAt.toISOString().slice(0, 10)}`, c.slug);

  const year = Number(today.slice(0, 4)), known = new Set(dates.map((d) => `${d.cafeId} ${d.date}`)), chez = new Map(towns.map((t) => [t.id, t.countryId]));
  // Chaque pays a ses fériés : le 27 avril se vérifie à Maastricht, pas à Liège.
  for (const [date, name, country] of pays.flatMap((p) => [...feries(year, p.slug), ...feries(year + 1, p.slug)].map((f) => [...f, p.id] as const))) {
    if (date < today || date > addDays(today, FERIE_JOURS)) continue;
    const weekday = (new Date(`${date}T12:00:00Z`).getUTCDay() + 6) % 7;
    // Un café déjà fermé ce jour de la semaine ne trompe personne.
    const silent = open.filter((c) => chez.get(c.cityId) === country && !known.has(`${c.id} ${date}`) && hoursOf.get(c.id)?.some((h) => h.weekday === weekday));
    for (const c of silent) add('ferie', 1, `${date}:${c.slug}`, `${name}, ${date}`, c.slug);
  }

  const left = new Map((await db.select({ id: redemptions.offerId, n: sql<number>`count(*)` }).from(redemptions).where(and(isNull(redemptions.usedAt), or(isNull(redemptions.expiresAt), gt(redemptions.expiresAt, now)))).groupBy(redemptions.offerId)).map((r) => [r.id, r.n]));
  for (const o of deals) {
    const c = list.find((x) => x.id === o.cafeId)!;
    if (c.status !== 'published') add('offre-cafe-ferme', left.get(o.id) ? 1 : 5, o.id, c.status, c.slug);
    else if (o.stock <= 0 || (o.endsAt && o.endsAt <= now)) add('offre-finie', 5, o.id, o.stock <= 0 ? 'épuisée' : 'terminée', c.slug);
  }

  const [asks, claims, edits, reports] = await Promise.all([
    db.select({ id: contributions.id, at: contributions.createdAt }).from(contributions).where(inArray(contributions.status, [...OPEN_STATUS])),
    db.select({ id: businessClaims.id, at: businessClaims.createdAt }).from(businessClaims).where(eq(businessClaims.status, 'pending')),
    db.select({ id: editRequests.id, at: editRequests.createdAt }).from(editRequests).where(eq(editRequests.status, 'pending')),
    listReports(db),
  ]);
  for (const [type, rows] of [['contribution', asks], ['revendication', claims], ['demande-gerant', edits], ['signalement', reports.map((x) => ({ id: x.id, at: x.updatedAt }))]] as const) for (const r of rows) add(type, 2, r.id, `reçu le ${r.at.toISOString().slice(0, 10)}`);

  for (const r of refs) {
    const inside = new Set(items.filter((i) => i.collectionId === r.id && i.version === r.version).map((i) => i.cafeId)), mine = listed.filter((c) => c.cityId === r.cityId);
    const gap = [...mine.filter((c) => !inside.has(c.id)).map((c) => `manque ${c.slug}`), ...[...inside].filter((id) => !mine.some((c) => c.id === id)).map((id) => `en trop ${list.find((c) => c.id === id)?.slug ?? id}`)];
    if (gap.length) add('selection', 3, r.slug, gap.join(', '));
  }
  for (const [key, group] of Map.groupBy(listed.filter((c) => c.quartier), (c) => `quartier:${towns.find((t) => t.id === c.cityId)!.slug}:${quartierSlug(c.quartier!)}`)) if (group.length >= 2 && !badgeArtSrc(key)) add('quartier-sans-dessin', 3, key, `${group.length} cafés`);
  // Le nom complet reste en base : seul son genre, public, sort d'ici.
  for (const kind of new Set(badges.map((b) => badgeKind(b.id)).filter((k) => !(k in BADGE_RULES.badges)))) add('sticker-inconnu', 3, kind, 'obtenu par au moins un membre');
  return out;
}

export interface Lien { cle: string; cafe: string; url: string }
export async function liens(db: Db): Promise<Lien[]> {
  const rows = await db.select().from(cafes).where(inArray(cafes.status, [...LISTED_STATUS])).orderBy(cafes.slug);
  return rows.flatMap((c) => (['website', 'instagram', 'facebook'] as const).flatMap((k) => (c[k] ? [{ cle: `lien:${c.slug}:${k}`, cafe: c.slug, url: c[k]! }] : [])));
}

/** Clé → preuve acceptée par Quentin, sauf si l'acceptation a été annulée. */
export async function ignorees(db: Db) {
  const rows = await db.select({ id: auditLog.id, action: auditLog.action, undoes: auditLog.undoes, payload: auditLog.payload }).from(auditLog).where(eq(auditLog.entity, 'audit')).orderBy(auditLog.createdAt);
  // Une annulation peut elle-même être annulée : l'acceptation tient alors à nouveau.
  const by = new Map(rows.filter((r) => r.undoes).map((r) => [r.undoes!, r.id])), gone = (id: string): boolean => by.has(id) && !gone(by.get(id)!);
  return new Map(rows.filter((r) => r.action === 'audit.ignore' && !gone(r.id)).map((r) => { const p = r.payload as { cle: string; preuve: string }; return [p.cle, p.preuve]; }));
}

/** Ce qui a changé depuis le rapport précédent. N'est « réglé » que ce qui a vraiment disparu : ni accepté, ni férié passé, ni lien impossible à vérifier cette fois. */
export function comparer(avant: string[], cles: string[], acceptees: string[], incertaines: string[], today: string) {
  const suivies = [...new Set([...cles, ...incertaines.filter((c) => avant.includes(c))])], passe = (c: string) => c.startsWith('ferie:') && c.slice(6, 16) < today;
  return { cles: suivies, nouvelles: cles.filter((c) => !avant.includes(c)), reglees: avant.filter((c) => !suivies.includes(c) && !acceptees.includes(c) && !passe(c)) };
}

/** Regroupe par type : une ligne se règle d'un coup. Rang d'abord, puis le plus rapide. */
export function actions(list: Anomalie[]) {
  return [...Map.groupBy(list, (a) => `${a.rang} ${a.type}`).values()].map((g) => {
    const t = TYPES[g[0].type], some = [...new Set(g.map((a) => a.cafe ?? a.cle.slice(a.type.length + 1)))];
    return { rang: g[0].rang, raison: RANGS[g[0].rang - 1], type: g[0].type, quoi: t.quoi, nombre: g.length, minutes: Math.min(g.length, 5) * t.minutes, dire: t.faire, premiers: some.slice(0, 5) };
  }).sort((a, b) => a.rang - b.rang || a.minutes - b.minutes || a.type.localeCompare(b.type));
}

export async function controler(db: Db, now: Date, plus: Anomalie[] = []) {
  const [found, skip] = await Promise.all([anomalies(db, now), ignorees(db)]), all = [...found, ...plus], left = all.filter((a) => skip.get(a.cle) !== a.preuve);
  return { anomalies: left, ignorees: all.length - left.length, acceptees: all.filter((a) => !left.includes(a)).map((a) => a.cle) };
}

/** Sans type : le compte par sujet. Avec un type : chaque anomalie et sa clé. */
export async function auditVoir(db: Db, args: Args, now: Date) {
  if (args.type && !TYPES[args.type]) throw new OpsError(`--type attend : ${Object.keys(TYPES).join(', ')}`);
  if (args.type === 'lien' || args.type === 'fichier') throw new OpsError('Les liens et les fichiers ne sont lus que par « scripts/ops/rapport.ts ».');
  const { anomalies: list, ignorees } = await controler(db, now);
  return args.type ? { quoi: TYPES[args.type].quoi, liste: list.filter((a) => a.type === args.type) } : { total: list.length, ignorees, sujets: actions(list) };
}
/** Cinq actions au plus. Les liens et les fichiers ne sont lus que par le rapport. */
export const auditPriorites = async (db: Db, _: Args, now: Date) => ({ aFaire: actions((await controler(db, now)).anomalies).slice(0, 5) });

export const ignorer: Operation = {
  name: 'audit ignorer', usage: 'audit ignorer --cle <clé donnée par « audit »> --raison "…"', options: ['cle', 'raison'], sensitive: false,
  async plan(db, args, now) {
    const cle = need(args.cle, 'cle'), raison = need(args.raison, 'raison'), lien = cle.startsWith('lien:') ? (await liens(db)).find((l) => l.cle === cle) : undefined;
    const preuve = lien?.url ?? (await anomalies(db, now)).find((a) => a.cle === cle)?.preuve;
    if (preuve === undefined) throw new OpsError(`Aucune anomalie « ${cle} » aujourd’hui.`);
    if ((await ignorees(db)).get(cle) === preuve) throw new OpsError('Déjà ignorée.');
    return { action: 'audit.ignore', entity: 'audit', entityId: cle, title: `Ignorer ${cle} (${preuve})`, payload: { cle, preuve, raison }, patches: [], journal: true, effects: ['Elle revient si la donnée change.'] };
  },
};
