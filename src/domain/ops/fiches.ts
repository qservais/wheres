// Le reste d'une fiche : horaires, dates particulières, déménagement, quartier, pastilles, enseigne, sélection éditoriale, lien Google.
import { and, eq, inArray, isNotNull, ne, sql } from 'drizzle-orm';
import type { Db } from '../../db/client';
import { businessManagers, cafeGroupMembers, cafeGroups, cafes, cities, fieldSources, openingExceptions, openingHours, placeLinks } from '../../db/schema';
import { haversineMeters } from '../../lib/geo';
import { toTime } from '../../lib/saisie';
import { OpsError, resolveCafe } from '../cafe-ops';
import { checkSlots, ClaimError } from '../claims';
import { LISTED_STATUS, MIN_ENVIE, quartierSlug } from '../cafes';
import { ATTRIBUTES, isAttribute } from '../contributions';
import { todayInBrussels } from '../secret-stickers';
import { context, need, today } from './cafes';
import { type Args, dateFree, dayIs, type Days, type Operation, type Patch, type Row } from './engine';

type Cafe = typeof cafes.$inferSelect;
type Slot = { opens: string; closes: string };
const FULL = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const dayOf = (w: string) => { const v = w.toLowerCase().replace(/\.$/, ''); return Math.max(DAYS.indexOf(v), FULL.indexOf(v)); };
const DAYS = ['lun', 'mar', 'mer', 'jeu', 'ven', 'sam', 'dim'];
/** Source affichée quand la vérification n'a pas d'adresse web. */
const METHOD_URL = 'https://wheres.coffee/fr/methode/';
export const SOURCE_TYPE = 'vérifié par la rédaction';

export const source = (v: string | undefined) => { const s = need(v, 'source'); return URL.canParse(s) && s.startsWith('https://') ? s : METHOD_URL; };
/** Une vérification ne recule jamais. */
const checkedAt = (now: Date, old?: Date) => Math.max(today(now), old ? +old : 0);
export const yes = (v: string | undefined, name: string) => { if (v !== undefined && v !== 'oui') throw new OpsError(`--${name} attend « oui ».`); return v === 'oui'; };
const onOff = (v: string | undefined) => { if (v !== 'oui' && v !== 'non') throw new OpsError('--valeur attend « oui » ou « non ».'); return v === 'oui'; };
const own = (c: Cafe, before: Row, after: Row): Patch => ({ table: 'cafes', key: { id: c.id }, before, after });

async function sourced(db: Db, cafeId: string, field: string, url: string, now: Date): Promise<Patch> {
  const old = await db.select().from(fieldSources).where(and(eq(fieldSources.cafeId, cafeId), eq(fieldSources.field, field), eq(fieldSources.sourceUrl, url))).get();
  return { table: 'field_sources', key: { cafe_id: cafeId, field, source_url: url }, before: old ? { source_type: old.sourceType, verified_at: +old.verifiedAt } : null, after: { source_type: SOURCE_TYPE, verified_at: checkedAt(now, old?.verifiedAt) } };
}

function slots(text: string): Slot[] {
  if (/^ferm[ée]$/i.test(text.trim())) return [];
  return text.split(',').map((part) => {
    const [a, b, more] = part.trim().split(/\s*[-–]\s*/);
    if (!a || !b || more !== undefined) throw new OpsError(`Créneau illisible : « ${part.trim()} » (attendu 08:00-18:00)`);
    return { opens: toTime(a), closes: toTime(b) };
  });
}
function check(rows: ({ weekday: number } & Slot)[]) { try { checkSlots(rows); } catch (e) { throw e instanceof ClaimError ? new OpsError(e.message) : e; } }

/** « lun-ven 08:00-18:00; sam 09:00-12:00,13:30-17:00; dim fermé » → jour (0 = lundi) : créneaux. Un jour absent n'est pas touché. */
export function readWeek(text: string): Map<number, Slot[]> {
  const week = new Map<number, Slot[]>();
  for (const part of text.split(';').map((p) => p.trim()).filter(Boolean)) {
    const m = /^([a-z]+\.?)(?:\s*[-–]\s*([a-z]+\.?))?\s+(.+)$/i.exec(part), from = m ? dayOf(m[1]) : -1, to = m?.[2] ? dayOf(m[2]) : from;
    if (!m || from < 0 || to < from) throw new OpsError(`Jour illisible : « ${part} » (attendu « lun-ven 08:00-18:00 »)`);
    for (let d = from; d <= to; d++) {
      if (week.has(d)) throw new OpsError(`« ${DAYS[d]} » est donné deux fois.`);
      week.set(d, slots(m[3]).sort((a, b) => a.opens.localeCompare(b.opens)));
    }
  }
  if (!week.size) throw new OpsError('--jours est requis');
  check([...week].flatMap(([weekday, s]) => s.map((x) => ({ weekday, ...x }))));
  return week;
}

const horaires: Operation = {
  name: 'cafe horaires', usage: 'cafe horaires --cafe <slug> --jours "lun-ven 08:00-18:00; sam 09:00-12:00,13:30-17:00; dim fermé" --source "…"   (un jour non cité ne change pas)', options: ['cafe', 'jours', 'source'], sensitive: false,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), week = readWeek(need(args.jours, 'jours')), url = source(args.source);
    const there = await db.select().from(openingHours).where(eq(openingHours.cafeId, cafe.id));
    // Sans aucun horaire, la fiche n'affiche rien ; avec un seul jour, elle dirait « Fermé » les six autres.
    if (!there.length && week.size < 7) throw new OpsError('La fiche n’a aucun horaire : donne les sept jours, sinon les autres s’afficheraient « Fermé ».');
    const row = (s: { closes: string; source: string; verifiedAt: number }): Row => ({ closes: s.closes, source: s.source, verified_at: s.verifiedAt });
    const patches = [...week].flatMap(([weekday, list]): Patch[] => {
      const old = there.filter((h) => h.weekday === weekday), key = (opens: string) => ({ cafe_id: cafe.id, weekday, opens });
      return [
        ...old.filter((h) => !list.some((s) => s.opens === h.opens)).map((h): Patch => ({ table: 'opening_hours', key: key(h.opens), before: row({ ...h, verifiedAt: +h.verifiedAt }), after: null })),
        ...list.map((s): Patch => { const h = old.find((x) => x.opens === s.opens); return { table: 'opening_hours', key: key(s.opens), before: h ? row({ ...h, verifiedAt: +h.verifiedAt }) : null, after: row({ closes: s.closes, source: url, verifiedAt: checkedAt(now, h?.verifiedAt) }) }; }),
      ];
    });
    const text = (list: Slot[]) => list.map((s) => `${s.opens}-${s.closes}`).join(',') || null, avant: Days = {}, apres: Days = {};
    for (const [d, list] of week) { avant[d] = text(there.filter((h) => h.weekday === d).sort((a, b) => a.opens.localeCompare(b.opens))); apres[d] = text(list); }
    patches.push(await sourced(db, cafe.id, 'horaires', url, now));
    return { payload: { jours: { avant, apres } }, guards: Object.entries(avant).map(([d, s]) => dayIs(cafe.id, +d, s)), action: 'cafe.set_hours', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : horaires (${[...week.keys()].sort().map((d) => DAYS[d]).join(', ')})`, patches, ...await context(db, cafe) };
  },
};

const date: Operation = {
  name: 'cafe date', usage: 'cafe date --cafe <slug> --date AAAA-MM-JJ (--ferme oui | --heures 10:00-16:00 | --retirer oui) --source "…"', options: ['cafe', 'date', 'ferme', 'heures', 'retirer', 'source'], sensitive: false,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), day = need(args.date, 'date'), c = await context(db, cafe);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(day) || Number.isNaN(Date.parse(day)) || new Date(day).toISOString().slice(0, 10) !== day) throw new OpsError('--date attend AAAA-MM-JJ.');
    if (day < todayInBrussels(now)) throw new OpsError('Cette date est passée.');
    const closed = yes(args.ferme, 'ferme'), away = yes(args.retirer, 'retirer');
    if ([closed, away, args.heures !== undefined].filter(Boolean).length !== 1) throw new OpsError('--ferme oui, --heures ou --retirer oui (un seul)');
    const rows = await db.select().from(openingExceptions).where(and(eq(openingExceptions.cafeId, cafe.id), eq(openingExceptions.date, day)));
    if (rows.length > 1) throw new OpsError(`Plusieurs lignes pour le ${day} : à démêler à la main d’abord.`);
    const old = rows[0], base = { action: 'cafe.set_date', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : le ${day}`, ...c };
    if (away) {
      if (!old) return { ...base, patches: [] };
      // Supprimer sa ligne perdrait sa note, qui ne doit pas entrer dans l'historique.
      const manager = old.createdBy && await db.select({ id: businessManagers.userId }).from(businessManagers).where(and(eq(businessManagers.cafeId, cafe.id), eq(businessManagers.userId, old.createdBy))).get();
      if (old.source === 'owner' || old.note || manager) throw new OpsError('Date posée par le gérant : c’est à lui de la retirer.');
      return { ...base, patches: [{ table: 'opening_exceptions', key: { id: old.id }, before: { cafe_id: cafe.id, date: day, closed: old.closed ? 1 : 0, opens: old.opens, closes: old.closes, source: old.source, created_by: old.createdBy, status: old.status }, after: null }] };
    }
    const url = source(args.source), list = closed ? [] : slots(args.heures!);
    if (!closed && list.length !== 1) throw new OpsError('--heures attend un seul créneau pour une date.');
    check(list.map((s) => ({ weekday: 0, ...s })));
    const after: Row = { closed: closed ? 1 : 0, opens: list[0]?.opens ?? null, closes: list[0]?.closes ?? null, source: url, status: 'approved' };
    const warnings = [...c.warnings, ...(old?.note ? ['Une note accompagne cette date et reste affichée : vérifie qu’elle convient encore.'] : [])];
    return {
      ...base, warnings, guards: old ? [] : [dateFree(cafe.id, day)], patches: [old
        ? { table: 'opening_exceptions', key: { id: old.id }, before: { closed: old.closed ? 1 : 0, opens: old.opens, closes: old.closes, source: old.source, status: old.status }, after }
        : { table: 'opening_exceptions', key: { id: `${cafe.id}-${day}` }, before: null, after: { cafe_id: cafe.id, date: day, ...after } }],
    };
  },
};

/** Au-delà, l'adresse n'est plus dans la ville : un café qui change de ville est un autre café du guide. */
export const CITY_RADIUS_M = 15_000;
/** Adresse et position données à la main, dans la ville. */
export async function place(db: Db, cityId: string, args: Args) {
  const address = need(args.adresse, 'adresse'), postal = need(args.cp, 'cp');
  if (address.length > 200 || !/^[0-9A-Z][0-9A-Z -]{2,9}$/i.test(postal)) throw new OpsError('Adresse ou code postal invalide.');
  const [lat, lon] = (['lat', 'lon'] as const).map((k) => { const v = need(args[k], k), n = Number(v); if (!/^-?\d+(\.\d+)?$/.test(v) || !Number.isFinite(n)) throw new OpsError(`--${k} attend un nombre.`); return n; });
  const city = (await db.select({ lat: cities.lat, lon: cities.lon, name: cities.nameFr }).from(cities).where(eq(cities.id, cityId)).get())!;
  if (Math.abs(lat) > 90 || Math.abs(lon) > 180 || haversineMeters(city, { lat, lon }) > CITY_RADIUS_M) throw new OpsError(`Position hors de ${city.name}.`);
  return { address, postal, lat, lon };
}
export const mapLink = (lat: number, lon: number) => `À vérifier avant l’accord : https://www.openstreetmap.org/?mlat=${lat}&mlon=${lon}#map=19/${lat}/${lon}`;
const demenager: Operation = {
  name: 'cafe demenager', usage: 'cafe demenager --cafe <slug> --adresse "…" --cp <code> --lat <n> --lon <n> --source "…" [--quartier "…"]', options: ['cafe', 'adresse', 'cp', 'lat', 'lon', 'source', 'quartier'], sensitive: true,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), url = source(args.source), { address, postal, lat, lon } = await place(db, cafe.cityId, args), c = await context(db, cafe);
    if (args.quartier !== undefined) await known(db, cafe.cityId, args.quartier);
    const moved = Math.round(haversineMeters(cafe, { lat, lon })), near = (await db.select({ slug: cafes.slug, lat: cafes.lat, lon: cafes.lon }).from(cafes).where(and(eq(cafes.cityId, cafe.cityId), ne(cafes.id, cafe.id)))).filter((o) => haversineMeters(o, { lat, lon }) < 50);
    const after: Row = { address, postal_code: postal, lat, lon, coords_source: url, ...(args.quartier === undefined ? {} : { quartier: args.quartier.trim() }) };
    const was: Row = { address: cafe.address, postal_code: cafe.postalCode, lat: cafe.lat, lon: cafe.lon, coords_source: cafe.coordsSource, quartier: cafe.quartier };
    return {
      action: 'cafe.move', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : déménagement, ${moved} m plus loin`,
      patches: [own(cafe, Object.fromEntries(Object.keys(after).map((k) => [k, was[k]])), after), await sourced(db, cafe.id, 'adresse', url, now)],
      effects: ['La page, le QR code, les visites, les avis et les favoris ne changent pas.', mapLink(lat, lon)], ...c,
      warnings: [...c.warnings, ...(args.quartier === undefined ? [] : await losesPage(db, cafe, args.quartier.trim())), ...(args.quartier === undefined ? [`Quartier gardé : ${cafe.quartier ?? 'aucun'}. Vérifie-le.`] : []), ...(near.length ? [`À moins de 50 m : ${near.map((n) => n.slug).join(', ')}.`] : []), 'Horaires et lien Google à revérifier.'],
    };
  },
};

/** Le nom du quartier fait la page et le sticker : une faute de frappe en créerait un nouveau. */
export async function known(db: Db, cityId: string, quartier: string) {
  const q = need(quartier, 'quartier');
  if (!await db.select({ id: cafes.id }).from(cafes).where(and(eq(cafes.cityId, cityId), eq(cafes.quartier, q))).limit(1).get()) throw new OpsError(`Quartier inconnu dans cette ville : ${q}`);
}
/** Une page de quartier demande trois cafés : en partir peut la faire disparaître. */
async function losesPage(db: Db, cafe: Cafe, to: string) {
  if (!cafe.quartier || cafe.quartier === to || !(LISTED_STATUS as readonly string[]).includes(cafe.status)) return [];
  const n = await db.$count(cafes, and(eq(cafes.cityId, cafe.cityId), eq(cafes.quartier, cafe.quartier), inArray(cafes.status, [...LISTED_STATUS])));
  return n === MIN_ENVIE ? [`La page du quartier ${cafe.quartier} disparaît : il n’y reste que ${MIN_ENVIE - 1} cafés.`] : [];
}
const quartier: Operation = {
  name: 'cafe quartier', usage: 'cafe quartier --cafe <slug> --quartier "<nom>" [--nouveau oui]', options: ['cafe', 'quartier', 'nouveau'], sensitive: false,
  async plan(db, args) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), name = need(args.quartier, 'quartier'), create = yes(args.nouveau, 'nouveau'), c = await context(db, cafe);
    if (!create) await known(db, cafe.cityId, name).catch((e) => { throw e instanceof OpsError ? new OpsError(`${e.message} (--nouveau oui pour le créer)`) : e; });
    const twin = create ? (await db.selectDistinct({ q: cafes.quartier }).from(cafes).where(and(eq(cafes.cityId, cafe.cityId), isNotNull(cafes.quartier)))).find((r) => r.q !== name && quartierSlug(r.q!) === quartierSlug(name)) : undefined;
    if (twin || !quartierSlug(name)) throw new OpsError(twin ? `Même page que « ${twin.q} » : utilise ce nom.` : 'Nom de quartier invalide.');
    const lost = await losesPage(db, cafe, name);
    return {
      action: 'cafe.set_quartier', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : ${cafe.quartier ?? 'aucun quartier'} → ${name}`, patches: [own(cafe, { quartier: cafe.quartier }, { quartier: name })],
      effects: ['Un sticker de quartier déjà obtenu reste acquis.', ...(create ? ['Nouveau quartier : une page de plus, sans dessin de sticker.'] : [])], ...c, warnings: [...c.warnings, ...lost], sensitive: !!c.sensitive || create || lost.length > 0,
    };
  },
};

const pastille: Operation = {
  name: 'cafe pastille', usage: `cafe pastille --cafe <slug> --pastille ${Object.keys(ATTRIBUTES).join('|')} --valeur oui|non --source "…"`, options: ['cafe', 'pastille', 'valeur', 'source'], sensitive: false,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), name = need(args.pastille, 'pastille'), on = onOff(args.valeur), url = source(args.source);
    if (!isAttribute(name)) throw new OpsError(`Pastille inconnue : ${name} (${Object.keys(ATTRIBUTES).join(', ')})`);
    const { column, value } = ATTRIBUTES[name], raw = (await db.get<{ v: string }>(sql`SELECT ${sql.identifier(column)} AS v FROM cafes WHERE id = ${cafe.id}`))!.v, list = JSON.parse(raw) as string[];
    const next = list.includes(value) === on ? raw : JSON.stringify(on ? [...list, value] : list.filter((v) => v !== value));
    return { action: 'cafe.set_attribute', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : ${name}, ${on ? 'oui' : 'non'}`, payload: { pastille: name }, patches: [own(cafe, { [column]: raw }, { [column]: next }), await sourced(db, cafe.id, value, url, now)], ...await context(db, cafe) };
  },
};

/** « Institution » : décision éditoriale, raison interne jamais affichée. */
const institution: Operation = {
  name: 'cafe institution', usage: 'cafe institution --cafe <slug> --valeur oui|non --raison "<note interne>"', options: ['cafe', 'valeur', 'raison'], sensitive: true,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), on = onOff(args.valeur), raison = need(args.raison, 'raison');
    return { action: on ? 'cafe.institution_set' : 'cafe.institution_unset', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : institution, ${on ? 'oui' : 'non'}`, payload: { raison }, patches: [own(cafe, { institution_at: cafe.institutionAt ? +cafe.institutionAt : null, institution_reason: cafe.institutionReason }, on ? { institution_at: cafe.institutionAt ? +cafe.institutionAt : today(now), institution_reason: raison } : { institution_at: null, institution_reason: null })], ...await context(db, cafe), sensitive: true };
  },
};
/** Retire ou rend le badge calculé « Chouchou du coin », sans toucher aux visites ni aux « j'aime ». */
const chouchou: Operation = {
  name: 'cafe chouchou', usage: 'cafe chouchou --cafe <slug> --valeur oui|non --raison "<note interne>"   (non : retire le badge calculé)', options: ['cafe', 'valeur', 'raison'], sensitive: true,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), on = onOff(args.valeur), raison = need(args.raison, 'raison'), was = cafe.popularSuppressedAt ? +cafe.popularSuppressedAt : null;
    return { action: on ? 'cafe.popular_restore' : 'cafe.popular_suppress', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : badge « Chouchou du coin » ${on ? 'permis' : 'retiré'}`, payload: { raison }, patches: [own(cafe, { popular_suppressed_at: was }, { popular_suppressed_at: on ? null : was ?? today(now) })], ...await context(db, cafe), sensitive: true };
  },
};

/** Adresses d'une même marque : regroupement visuel seulement, chaque adresse reste un café distinct. */
const enseigne: Operation = {
  name: 'cafe enseigne', usage: 'cafe enseigne --cafe <slug> (--enseigne <slug> [--nom "…"] | --retirer oui)', options: ['cafe', 'enseigne', 'nom', 'retirer'], sensitive: true,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), away = yes(args.retirer, 'retirer'), c = await context(db, cafe);
    if (away === (args.enseigne !== undefined)) throw new OpsError('--enseigne ou --retirer oui (un seul)');
    if (away && args.nom !== undefined) throw new OpsError('--nom ne va pas avec --retirer.');
    const members = (id: string) => db.select({ id: cafes.id, slug: cafes.slug }).from(cafeGroupMembers).innerJoin(cafes, eq(cafes.id, cafeGroupMembers.cafeId)).where(eq(cafeGroupMembers.groupId, id)).orderBy(cafes.slug);
    const from = await db.select({ id: cafeGroups.id, cityId: cafeGroups.cityId, slug: cafeGroups.slug, name: cafeGroups.name, createdAt: cafeGroups.createdAt }).from(cafeGroupMembers).innerJoin(cafeGroups, eq(cafeGroups.id, cafeGroupMembers.groupId)).where(eq(cafeGroupMembers.cafeId, cafe.id)).get();
    const base = { action: away ? 'cafe.group_clear' : 'cafe.group_set', entity: 'cafe', entityId: cafe.id, ...c, sensitive: true }, member = (groupId: string | null): Patch => ({ table: 'cafe_group_members', key: { cafe_id: cafe.id }, before: from ? { group_id: from.id } : null, after: groupId ? { group_id: groupId } : null });
    if (away) {
      // L'enseigne quittée, si elle est vide, reste en base : invisible, et une autre adresse peut la reprendre.
      return { ...base, title: `${cafe.name} : quitte l’enseigne ${from?.name ?? '(aucune)'}`, patches: from ? [member(null)] : [] };
    }
    const slug = need(args.enseigne, 'enseigne'), id = `${cafe.cityId}:${slug}`;
    if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug)) throw new OpsError(`Slug invalide : ${slug}`);
    const to = await db.select().from(cafeGroups).where(eq(cafeGroups.id, id)).get(), name = args.nom?.trim() || to?.name;
    if (!name) throw new OpsError('--nom est requis pour une nouvelle enseigne');
    const others = (await members(id)).filter((m) => m.id !== cafe.id).map((m) => m.slug);
    return {
      ...base, title: `${cafe.name} : enseigne ${name}`, effects: ['Regroupement visuel : chaque adresse garde ses visites et ses compteurs.'],
      patches: [to ? { table: 'cafe_groups', key: { id }, before: { name: to.name }, after: { name } } : { table: 'cafe_groups', key: { id }, before: null, after: { city_id: cafe.cityId, slug, name, created_at: today(now) } }, member(id)],
      warnings: [...c.warnings, ...(others.length ? [`${to!.name === name ? 'Déjà dans cette enseigne' : 'Renommée aussi pour'} : ${others.join(', ')}.`] : [])],
    };
  },
};

/** Validation humaine d'un rapprochement : seul l'identifiant Google est gardé, avec ses dates. */
const google: Operation = {
  name: 'cafe google', usage: 'cafe google --cafe <slug> --place <identifiant Google>', options: ['cafe', 'place'], sensitive: true,
  async plan(db, args, now) {
    const place = need(args.place, 'place');
    if (!/^[A-Za-z0-9_-]{10,}$/.test(place)) throw new OpsError(`Identifiant Google invalide : ${place}`);
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), l = await db.select().from(placeLinks).where(eq(placeLinks.cafeId, cafe.id)).get(), at = today(now);
    return {
      action: 'place.confirm', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : lien Google`, ...await context(db, cafe), sensitive: true,
      patches: [{ table: 'place_links', key: { cafe_id: cafe.id }, before: l ? { place_id: l.placeId, match_status: l.matchStatus, matched_at: l.matchedAt ? +l.matchedAt : null, checked_at: l.checkedAt ? +l.checkedAt : null } : null, after: { ...(l ? {} : { provider: 'google' }), place_id: place, match_status: 'confirmed', matched_at: at, checked_at: at } }],
    };
  },
};

export const FICHE_OPS: readonly Operation[] = [horaires, date, demenager, quartier, pastille, enseigne, institution, chouchou, google];
