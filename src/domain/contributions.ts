// Les Éclaireurs du café : un membre propose, la rédaction tranche. Côté membre seulement (envoi, suivi, retrait, question du ticket, stickers).
// Aucune écriture sur une fiche ici : les décisions passent par scripts/ops/contributions.ts (mode d'emploi : docs/eclaireurs.md).
import { and, count, desc, eq, gte, inArray, isNotNull, lt, max, ne, sql, type SQL } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, contributionPrompts, contributions, countries, cafeMedia, fieldSources, openingHours, user, userBadges, visits, CONTRIBUTION_KIND, type CONTRIBUTION_STATUS } from '../db/schema';
import { ulid } from '../lib/id';
import { deletePhoto } from './cafe-ops';
import { ECLAIREURS } from '../lib/features';
import { t, type MessageKey } from '../lib/i18n';
import { readDay, toTime } from '../lib/saisie';
import { checkSlots, ClaimError, PROOF_RETENTION_MS } from './claims';
import { fold, VISIBLE_STATUS } from './cafes';
import { sniffPhoto } from './collection';
import { todayInBrussels } from './secret-stickers';

export type Contribution = typeof contributions.$inferSelect;
export type ContributionKind = (typeof CONTRIBUTION_KIND)[number];
export type ContributionStatus = (typeof CONTRIBUTION_STATUS)[number];
/** En attente d'une décision : retirable par le membre, décidable par la rédaction. */
export const OPEN_STATUS = ['pending', 'review'] as const;
export const isKind = (k: unknown): k is ContributionKind => CONTRIBUTION_KIND.includes(k as ContributionKind);

/** Refus d'une proposition : statut HTTP et clé du message (src/i18n). */
export class ContributionError extends Error {
  constructor(public status: 403 | 404 | 409 | 422 | 429 | 503, public key: MessageKey, public matches?: Match[]) { super(key); }
}
const bad = (key: MessageKey) => new ContributionError(422, key);

// ── Catalogue des équipements et spécialités ─────────────────────────────────

/** Ce qu'un membre peut confirmer ou corriger : une pastille du guide (`tag`) ou une ligne de « On y trouve » (`specialty`). */
export const ATTRIBUTES = {
  terrasse: { column: 'tags', value: 'terrasse' },
  chiens: { column: 'tags', value: 'chiens' },
  teletravail: { column: 'tags', value: 'teletravail' }, // le Wi-Fi annoncé, rien d'autre
  // « On peut travailler sur son ordi ici ? » : l'accueil du travail (WORK_PLACE dans domain/cafes), jamais le Wi-Fi.
  travail: { column: 'specialties', value: 'télétravail' },
  'lait-vegetal': { column: 'specialties', value: 'lait végétal' },
  specialty: { column: 'tags', value: 'specialty' },
  torrefaction: { column: 'tags', value: 'torrefaction' },
  filtre: { column: 'tags', value: 'filtre' },
  matcha: { column: 'tags', value: 'matcha' },
  brunch: { column: 'tags', value: 'brunch' },
  patisserie: { column: 'tags', value: 'patisserie' },
} as const;
export type Attribute = keyof typeof ATTRIBUTES;
export const isAttribute = (a: unknown): a is Attribute => typeof a === 'string' && Object.hasOwn(ATTRIBUTES, a);

// ── Charges utiles ───────────────────────────────────────────────────────────

export type Slot = { opens: string; closes: string };
/** Jour → créneaux ; [] = fermé ; null = le membre sait que c'est faux, pas ce qui est juste. Un jour absent n'est pas concerné. */
export type HoursPayload = { days: Record<string, Slot[] | null> };
export type Payload =
  | ({ kind: 'hours' } & HoursPayload)
  | { kind: 'exception'; date: string; closed: boolean; opens: string | null; closes: string | null }
  | { kind: 'closure'; state: 'temporary' | 'permanent' | 'reopened'; from: string | null; to: string | null }
  | { kind: 'address'; address: string; postalCode: string | null; moved: boolean }
  | { kind: 'attribute'; attribute: Attribute; value: 'yes' | 'no' | 'unknown' }
  | { kind: 'photo'; use: 'proof' | 'gallery'; credit: string | null }
  | { kind: 'other' }
  | { kind: 'new_place'; name: string; city: string; address: string | null; link: string | null };

const DAY = /^\d{4}-\d{2}-\d{2}$/;
const isDay = (v: string) => { const d = new Date(`${v}T12:00:00Z`); return DAY.test(v) && !Number.isNaN(+d) && d.toISOString().slice(0, 10) === v; };
/** Lien saisi à la main : une adresse web, jamais ouverte par nos serveurs. */
const isLink = (v: string) => v.length <= 500 && URL.canParse(v) && ['https:', 'http:'].includes(new URL(v).protocol) && new URL(v).hostname.includes('.');

/** Lit le formulaire. `text` : le mot libre du membre, gardé à part du reste. Les heures passent par la même règle que l'espace gérant. */
export function readPayload(kind: ContributionKind, form: FormData, today = todayInBrussels()): Payload & { text?: string } {
  const get = (k: string, n = 200) => String(form.get(k) ?? '').trim().replace(/\s+/g, ' ').slice(0, n);
  const text = get('texte', 500);
  const slots = (prefix: string, weekday: number): Slot[] => {
    const rows = (form.get(`${prefix}-deux`) === 'oui' ? [1, 2] : [1]).map((i) => ({ weekday, opens: toTime(get(`${prefix}-o${i}`)), closes: toTime(get(`${prefix}-c${i}`)) })).filter((s) => s.opens || s.closes);
    if (!rows.length) throw bad('contrib.err.hours');
    try { checkSlots(rows); } catch (e) { throw e instanceof ClaimError ? bad('contrib.err.hours') : e; }
    return rows.map(({ opens, closes }) => ({ opens, closes })).sort((a, b) => a.opens.localeCompare(b.opens));
  };
  const body = (): Payload => {
    switch (kind) {
      case 'hours': {
        const picked = [...new Set(form.getAll('jour').map(Number))].filter((d) => Number.isInteger(d) && d >= 0 && d <= 6).sort();
        if (!picked.length) throw bad('contrib.err.day');
        return { kind, days: Object.fromEntries(picked.map((d) => {
          const state = get(`j${d}`);
          if (!['open', 'closed', 'unknown'].includes(state)) throw bad('contrib.err.hours');
          return [d, state === 'open' ? slots(`j${d}`, d) : state === 'closed' ? [] : null];
        })) };
      }
      case 'exception': {
        const date = readDay(form, 'date'), state = get('etat');
        if (!isDay(date) || date < today || date > `${Number(today.slice(0, 4)) + 1}${today.slice(4)}`) throw bad('contrib.err.date');
        if (state !== 'open' && state !== 'closed') throw bad('contrib.err.choice');
        const [s] = state === 'open' ? slots('ex', 0) : [];
        return { kind, date, closed: !s, opens: s?.opens ?? null, closes: s?.closes ?? null };
      }
      case 'closure': {
        const state = get('etat') as 'temporary';
        if (!['temporary', 'permanent', 'reopened'].includes(state)) throw bad('contrib.err.choice');
        const from = readDay(form, 'du') || null, to = readDay(form, 'au') || null;
        if (state !== 'temporary') return { kind, state, from: null, to: null };
        if ((from && !isDay(from)) || (to && !isDay(to)) || (from && to && to < from)) throw bad('contrib.err.date');
        return { kind, state, from, to };
      }
      case 'address': {
        const address = get('adresse');
        if (address.length < 4) throw bad('contrib.err.address');
        const moved = get('demenage');
        if (moved !== 'oui' && moved !== 'non') throw bad('contrib.err.choice');
        return { kind, address, postalCode: get('cp', 12) || null, moved: moved === 'oui' };
      }
      case 'attribute': {
        const attribute = get('attribut'), value = get('valeur') as 'yes';
        if (!isAttribute(attribute) || !['yes', 'no', 'unknown'].includes(value)) throw bad('contrib.err.choice');
        return { kind, attribute, value };
      }
      case 'photo': {
        const use = get('usage');
        if (use !== 'proof' && use !== 'gallery') throw bad('contrib.err.choice');
        // Galerie : trois accords distincts, jamais déduits l'un de l'autre.
        if (use === 'gallery' && !['droits', 'publication', 'personnes'].every((k) => form.get(k) === 'oui')) throw bad('contrib.err.rights');
        const credit = get('credit', 60) || null;
        if (use === 'gallery' && !credit) throw bad('contrib.err.credit');
        return { kind, use, credit };
      }
      case 'new_place': {
        const name = get('nom', 120), city = get('ville', 80), address = get('adresse') || null, link = get('lien', 501) || null;
        if (name.length < 2 || city.length < 2) throw bad('contrib.err.place');
        if (link && !isLink(link)) throw bad('contrib.err.link');
        if (!address && !link) throw bad('contrib.err.where');
        return { kind, name, city, address, link };
      }
      case 'other':
        if (text.length < 5) throw bad('contrib.err.text');
        return { kind };
    }
  };
  const payload = body();
  if (payload.kind === 'closure' && payload.state === 'permanent' && text.length < 5) throw bad('contrib.err.reason');
  return text ? { ...payload, text } : payload;
}

/** Une valeur corrigée par la rédaction passe par les mêmes contrôles qu'un envoi. */
export const payloadOf = (c: Pick<Contribution, 'kind' | 'payload'>) => ({ ...c.payload, kind: c.kind }) as Payload & { text?: string };

// ── État de la fiche ─────────────────────────────────────────────────────────

/**
 * La valeur actuelle que vise une proposition, lue en une expression SQL qui rend un texte. Gardée à l'envoi (`before`), relue avant la décision,
 * et comparée une dernière fois dans la transaction : une fiche modifiée entre-temps bloque l'écriture. null : rien à comparer.
 */
export function probe(p: Payload, cafeId: string | null): SQL<string> | null {
  if (!cafeId) return null;
  switch (p.kind) {
    case 'hours': {
      const days = sql.join(Object.keys(p.days).map((d) => sql`${Number(d)}`), sql`, `);
      return sql`(SELECT json_group_array(json_array(weekday, opens, closes, source, verified_at)) FROM (SELECT * FROM opening_hours WHERE cafe_id = ${cafeId} AND weekday IN (${days}) ORDER BY weekday, opens))`;
    }
    case 'exception':
      return sql`(SELECT json_group_array(json_array(id, closed, opens, closes, note, source, created_by, status)) FROM (SELECT * FROM opening_exceptions WHERE cafe_id = ${cafeId} AND date = ${p.date} ORDER BY id))`;
    case 'closure':
      return sql`(SELECT status FROM cafes WHERE id = ${cafeId})`;
    case 'address':
      return sql`(SELECT json_array(address, postal_code, lat, lon) FROM cafes WHERE id = ${cafeId})`;
    case 'attribute': {
      const { column, value } = ATTRIBUTES[p.attribute];
      return sql`(SELECT CASE WHEN EXISTS (SELECT 1 FROM json_each(cafes.${sql.raw(column)}) WHERE value = ${value}) THEN 'yes' ELSE 'no' END FROM cafes WHERE id = ${cafeId})`;
    }
    default:
      return null;
  }
}
export async function readProbe(db: Db, p: Payload, cafeId: string | null): Promise<string | null> {
  const q = probe(p, cafeId);
  return q ? (await db.get<{ v: string | null }>(sql`SELECT ${q} AS v`))?.v ?? null : null;
}

// ── Cafés ressemblants ───────────────────────────────────────────────────────

export type Match = { id: string; name: string; address: string; href: string };
/** « 12, rue de l'Université », « Rue de l'Université, 12 » et « Rue de l’Universite 12 » : mêmes mots, sans ordre ni ponctuation. */
const words = (s: string) => fold(s).replace(/[^a-z0-9]+/g, ' ').trim();
export const streetKey = (s: string) => words(s.split(',').slice(0, /^\s*\d+\w?\s*,|^[^,\d]+,\s*\d+\w?\s*(,|$)/.test(s) ? 2 : 1).join(' ')).split(' ').sort().join(' ');

/** Fiches du guide qui ressemblent à une proposition (même nom ou même rue et numéro, dans la ville). Une suggestion : jamais une fusion. */
export async function similarCafes(db: Db, lang: string, p: { name: string; city: string; address?: string | null }): Promise<Match[]> {
  const rows = await db.select({ id: cafes.id, slug: cafes.slug, name: cafes.name, address: cafes.address, city: cities.nameFr, citySlug: cities.slug, country: countries.slug })
    .from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(inArray(cafes.status, [...VISIBLE_STATUS]), eq(cities.status, 'published')));
  const name = words(p.name), city = words(p.city), street = p.address && /\d/.test(p.address) ? streetKey(p.address) : null;
  return rows.filter((c) => {
    if (words(c.city) !== city) return false;
    const n = words(c.name);
    return n === name || (Math.min(n.length, name.length) >= 4 && (n.includes(name) || name.includes(n))) || (!!street && streetKey(c.address) === street);
  }).slice(0, 5).map((c) => ({ id: c.id, name: c.name, address: c.address, href: `/${lang}/${c.country}/${c.citySlug}/${c.slug}/` }));
}

// ── Photos ───────────────────────────────────────────────────────────────────

export const PHOTO_PREFIX = 'contrib/';
/** Réencode une photo en WebP, sans aucune métadonnée. Fourni par l'appelant (Cloudflare Images dans le Worker). */
export type Reencode = (photo: Blob) => Promise<ArrayBuffer>;

/** Réencodage par Cloudflare Images : 1 600 px de grand côté, et le fichier d'origine n'est gardé nulle part. */
export const reencodeWith = (images: ImagesBinding): Reencode => async (photo) => {
  const out = await images.input(photo.stream()).transform({ width: 1600, height: 1600, fit: 'scale-down' }).output({ format: 'image/webp', quality: 82 });
  return new Response(out.image()).arrayBuffer();
};
const isWebp = (b: ArrayBuffer) => { const h = new TextDecoder('latin1').decode(b.slice(0, 12)); return h.startsWith('RIFF') && h.endsWith('WEBP'); };

async function storePhoto(bucket: R2Bucket, reencode: Reencode, userId: string, photo: File): Promise<string> {
  if (!(await sniffPhoto(photo))) throw bad('contrib.err.photo');
  let clean: ArrayBuffer;
  try { clean = await reencode(photo); } catch (e) {
    // Pas de photo nettoyée, pas de photo : l'original ne prend jamais sa place.
    console.error('[eclaireurs] photo non réencodée :', e instanceof Error ? e.message : e);
    throw new ContributionError(503, 'contrib.err.photo_later');
  }
  if (!isWebp(clean)) throw new ContributionError(503, 'contrib.err.photo_later');
  const key = `${PHOTO_PREFIX}${userId}/${ulid()}.webp`;
  await bucket.put(key, clean, { httpMetadata: { contentType: 'image/webp' } });
  return key;
}

// ── Envoi, suivi, retrait ────────────────────────────────────────────────────

export const DAILY_MAX = 20;
export interface Submission { cafeId: string | null; clientKey: string; payload: Payload & { text?: string }; photo?: File | null; /** « C'est une autre adresse » : le membre a vu les fiches ressemblantes. */ distinct?: boolean }

/** Enregistre une proposition. Un double envoi (même clé, ou même contenu encore en attente) rend la première : rien n'est créé deux fois. */
export async function submitContribution(db: Db, userId: string, s: Submission, io: { bucket: R2Bucket; reencode: Reencode; lang?: string }, now = new Date()): Promise<{ id: string; created: boolean }> {
  const { kind, ...payload } = s.payload;
  if (!/^[\w-]{8,64}$/.test(s.clientKey)) throw bad('contrib.err.generic');
  const known = await db.select({ id: contributions.id }).from(contributions).where(and(eq(contributions.userId, userId), eq(contributions.clientKey, s.clientKey))).get();
  if (known) return { id: known.id, created: false };

  const cafeId = kind === 'new_place' ? null : s.cafeId;
  if (kind !== 'new_place') {
    const cafe = cafeId ? await db.select({ status: cafes.status }).from(cafes).where(and(eq(cafes.id, cafeId), inArray(cafes.status, [...VISIBLE_STATUS]))).get() : undefined;
    if (!cafe) throw new ContributionError(404, 'contrib.err.cafe');
    if (s.payload.kind === 'closure' && s.payload.state === 'reopened' && cafe.status === 'published') throw bad('contrib.err.open');
  }
  if (s.payload.kind === 'photo' && !s.photo?.size) throw bad('contrib.err.photo_missing');

  const json = JSON.stringify(payload);
  const twin = await db.select({ id: contributions.id }).from(contributions).where(and(
    eq(contributions.userId, userId), eq(contributions.kind, kind), inArray(contributions.status, [...OPEN_STATUS]),
    cafeId ? eq(contributions.cafeId, cafeId) : sql`${contributions.cafeId} IS NULL`, sql`${contributions.payload} = ${json}`)).get();
  if (twin && !s.photo?.size) return { id: twin.id, created: false };
  const day = await db.select({ n: count() }).from(contributions).where(and(eq(contributions.userId, userId), gte(contributions.createdAt, new Date(+now - 86_400_000)))).get();
  if ((day?.n ?? 0) >= DAILY_MAX) throw new ContributionError(429, 'contrib.err.many');
  if (s.payload.kind === 'new_place' && !s.distinct) {
    const matches = await similarCafes(db, io.lang ?? 'fr', s.payload);
    if (matches.length) throw new ContributionError(409, 'contrib.match.title', matches);
  }

  const before = await readProbe(db, s.payload, cafeId);
  const photoKey = s.photo?.size ? await storePhoto(io.bucket, io.reencode, userId, s.photo) : null;
  const id = ulid(+now);
  const rows = await db.insert(contributions).values({ id, clientKey: s.clientKey, userId, cafeId, kind, payload, before, photoKey, createdAt: now }).onConflictDoNothing().returning({ id: contributions.id })
    .catch(async (e) => { if (photoKey) await io.bucket.delete(photoKey); throw e; });
  if (rows.length) return { id, created: true };
  // Deux envois en même temps : le premier arrivé gagne, la photo du second est effacée.
  if (photoKey) await io.bucket.delete(photoKey);
  const first = await db.select({ id: contributions.id }).from(contributions).where(and(eq(contributions.userId, userId), eq(contributions.clientKey, s.clientKey))).get();
  return { id: first!.id, created: false };
}

/** Retrait par le membre, tant que rien n'est décidé. La photo part tout de suite. */
export async function withdrawContribution(db: Db, bucket: R2Bucket, userId: string, id: string, now = new Date()): Promise<boolean> {
  const mine = and(eq(contributions.id, id), eq(contributions.userId, userId));
  const row = await db.select({ photoKey: contributions.photoKey, published: cafeMedia.r2Key }).from(contributions).leftJoin(cafeMedia, eq(cafeMedia.id, contributions.mediaId)).where(mine).get();
  const done = await db.update(contributions).set({ status: 'withdrawn', photoKey: null, decidedAt: now })
    .where(and(mine, inArray(contributions.status, [...OPEN_STATUS]))).returning({ id: contributions.id });
  // Une photo publiée, puis retirée et remise dans la file, garde aussi ses fichiers de fiche : le retrait les efface.
  if (done.length && row?.photoKey) await bucket.delete(row.photoKey);
  if (done.length && row?.published) await deletePhoto(bucket, row.published);
  return done.length > 0;
}

/** Les propositions d'un membre, les plus récentes d'abord. Ni note interne, ni source, ni autre membre. */
export function myContributions(db: Db, userId: string, limit = 200) {
  return db.select({
    id: contributions.id, kind: contributions.kind, payload: contributions.payload, status: contributions.status, memberReason: contributions.memberReason,
    hasPhoto: isNotNull(contributions.photoKey), createdAt: contributions.createdAt, decidedAt: contributions.decidedAt,
    cafe: cafes.name, cafeSlug: cafes.slug, city: cities.nameFr, citySlug: cities.slug, country: countries.slug, cafeStatus: cafes.status,
  }).from(contributions).leftJoin(cafes, eq(cafes.id, contributions.cafeId)).leftJoin(cities, eq(cities.id, cafes.cityId)).leftJoin(countries, eq(countries.id, cities.countryId))
    .where(eq(contributions.userId, userId)).orderBy(desc(contributions.createdAt)).limit(limit);
}
export type MyContribution = Awaited<ReturnType<typeof myContributions>>[number];

/** Une proposition telle que son auteur la lit : son nom, si sa fiche est en ligne, si elle peut encore se retirer. */
export function contributionLine(c: MyContribution) {
  const p = payloadOf(c);
  return { name: c.cafe ?? (p.kind === 'new_place' ? p.name : ''), linked: !!c.cafeSlug && c.cafeStatus !== 'draft' && c.cafeStatus !== 'to_verify', open: (OPEN_STATUS as readonly string[]).includes(c.status) };
}

/** Le mot du suivi : titre et phrase, selon la décision. */
export function decisionMessage(c: Pick<MyContribution, 'kind' | 'status' | 'cafe' | 'city' | 'memberReason'>, lang = 'fr'): { title: string; body: string } | null {
  const v = { cafe: c.cafe ?? '', city: c.city ?? '' };
  switch (c.status) {
    case 'accepted':
      return c.kind === 'new_place' ? { title: t(lang, 'contrib.msg.place.title'), body: t(lang, 'contrib.msg.place.body', v) }
        : { title: t(lang, 'contrib.msg.ok.title'), body: t(lang, c.kind === 'hours' || c.kind === 'exception' ? 'contrib.msg.hours.body' : c.kind === 'photo' ? 'contrib.msg.photo.body' : 'contrib.msg.ok.body', v) };
    case 'duplicate': return { title: t(lang, 'contrib.status.duplicate'), body: t(lang, 'contrib.msg.duplicate.body') };
    case 'refused': return { title: t(lang, 'contrib.status.refused'), body: [t(lang, 'contrib.msg.refused.body'), c.memberReason].filter(Boolean).join(' ') };
    case 'cancelled': return { title: t(lang, 'contrib.status.cancelled'), body: [t(lang, 'contrib.msg.cancelled.body'), c.memberReason].filter(Boolean).join(' ') };
    default: return null;
  }
}

// ── Stickers ─────────────────────────────────────────────────────────────────

/** Les huit stickers : ce qu'ils comptent et combien. Ids définitifs, sans woffees, sans effet sur le classement. */
export const ECLAIREUR_STICKERS = {
  'coup-de-pouce': ['accepted', 1], 'oeil-de-lynx': ['correction', 5], 'a-la-bonne-heure': ['hours', 5], 'denicheur-de-pepites': ['new_place', 1],
  paparazzi: ['photo', 5], 'guide-du-coin': ['accepted', 15], eclaireur: ['accepted', 30], 'la-redaction': ['accepted', 100],
} as const;
export type EclaireurMetric = (typeof ECLAIREUR_STICKERS)[keyof typeof ECLAIREUR_STICKERS][0];
const CORRECTIONS: readonly ContributionKind[] = ['hours', 'exception', 'closure', 'address', 'attribute', 'other'];

/** Propositions validées, une fois chacune : une proposition fait avancer plusieurs objectifs, mais ne compte qu'une fois dans chacun. */
export async function contributionMetrics(db: Db, userId: string): Promise<Record<EclaireurMetric, number>> {
  const rows = await db.select({ kind: contributions.kind, published: sql<number>`${contributions.mediaId} IS NOT NULL`, n: count() }).from(contributions)
    .where(and(eq(contributions.userId, userId), eq(contributions.status, 'accepted'))).groupBy(contributions.kind, sql`2`);
  const sum = (f: (r: (typeof rows)[number]) => boolean) => rows.filter(f).reduce((n, r) => n + r.n, 0);
  return {
    accepted: sum(() => true),
    correction: sum((r) => CORRECTIONS.includes(r.kind)),
    hours: sum((r) => r.kind === 'hours' || r.kind === 'exception'),
    new_place: sum((r) => r.kind === 'new_place'),
    photo: sum((r) => r.kind === 'photo' && !!r.published), // une photo publiée, jamais un justificatif
  };
}

/** Attribue les stickers atteints et rend les nouveaux. Rejouable ; un sticker acquis n'est jamais retiré. */
export async function awardEclaireurs(db: Db, userId: string, ruleVersion: number, now = new Date()): Promise<string[]> {
  const m = await contributionMetrics(db, userId);
  const due = Object.entries(ECLAIREUR_STICKERS).filter(([, [metric, target]]) => m[metric] >= target).map(([id]) => id);
  if (!due.length) return [];
  const rows = await db.insert(userBadges).values(due.map((badgeId) => ({ userId, badgeId, ruleVersion, awardedAt: now }))).onConflictDoNothing().returning({ id: userBadges.badgeId });
  return rows.map((r) => r.id);
}

// ── Question facultative du ticket ───────────────────────────────────────────

/** Champs demandés, dans l'ordre de préférence. */
export const QUESTIONS = { hours: null, terrace: 'terrasse', dogs: 'chiens', laptop: 'travail', milk: 'lait-vegetal' } as const satisfies Record<string, Attribute | null>;
export type QuestionField = keyof typeof QUESTIONS;
export const ANSWERS = ['yes', 'no', 'unknown', 'skip'] as const;
const EVERY = 4, WEEK = 7 * 86_400_000, REPEAT = 90 * 86_400_000, STALE = 180 * 86_400_000;

/**
 * Après une visite confirmée : une question, au plus, si c'est le tour. Une visite confirmée sur quatre, une par semaine, jamais deux fois le même
 * sujet à la même adresse en 90 jours, et seulement sur une information absente ou ancienne. Le choix est écrit : relire le ticket ne le change pas.
 */
export async function offerQuestion(db: Db, userId: string, visit: { id: string; cafeId: string; visitedOn: string }, now = new Date()): Promise<QuestionField | null> {
  if (!ECLAIREURS) return null;
  const [me, seen, last, asked] = await Promise.all([
    db.select({ hide: user.hideQuestions }).from(user).where(eq(user.id, userId)).get(),
    db.select({ n: count() }).from(visits).where(and(eq(visits.userId, userId), eq(visits.confirmation, 'confirmed'))).get(),
    db.select({ at: max(contributionPrompts.askedAt) }).from(contributionPrompts).where(eq(contributionPrompts.userId, userId)).get(),
    db.select({ field: contributionPrompts.field }).from(contributionPrompts)
      .where(and(eq(contributionPrompts.userId, userId), eq(contributionPrompts.cafeId, visit.cafeId), gte(contributionPrompts.askedAt, new Date(+now - REPEAT)))),
  ]);
  if (!me || me.hide || !seen?.n || seen.n % EVERY || (last?.at && +now - +last.at < WEEK)) return null;
  const [cafe, hours, checked] = await Promise.all([
    db.select({ status: cafes.status, tags: cafes.tags, specialties: cafes.specialties }).from(cafes).where(eq(cafes.id, visit.cafeId)).get(),
    db.select({ weekday: openingHours.weekday, at: openingHours.verifiedAt }).from(openingHours).where(eq(openingHours.cafeId, visit.cafeId)),
    db.select({ field: fieldSources.field, at: fieldSources.verifiedAt }).from(fieldSources).where(eq(fieldSources.cafeId, visit.cafeId)),
  ]);
  if (!cafe || cafe.status !== 'published') return null;
  const done = new Set(asked.map((a) => a.field)), today = weekdayOf(visit.visitedOn);
  const field = (Object.keys(QUESTIONS) as QuestionField[]).find((f) => {
    if (done.has(f)) return false;
    const a = QUESTIONS[f];
    // Horaires : rien à comparer sans créneau ce jour-là.
    if (!a) return hours.some((h) => h.weekday === today && +now - +h.at > STALE);
    const { column, value } = ATTRIBUTES[a];
    return !(cafe[column] as string[]).includes(value) && !checked.some((c) => c.field === value && +now - +c.at < STALE);
  });
  if (!field) return null;
  const rows = await db.insert(contributionPrompts).values({ visitId: visit.id, userId, cafeId: visit.cafeId, field, askedAt: now }).onConflictDoNothing().returning({ field: contributionPrompts.field });
  return rows.length ? field : null;
}
/** 0 = lundi, comme opening_hours. */
export const weekdayOf = (day: string) => (new Date(`${day}T12:00:00Z`).getUTCDay() + 6) % 7;

/** La question encore sans réponse d'une visite, avec les créneaux du jour si elle porte sur les horaires. */
export async function questionFor(db: Db, userId: string, visitId: string) {
  if (!ECLAIREURS) return null;
  const q = await db.select({ field: contributionPrompts.field, cafeId: contributionPrompts.cafeId, day: visits.visitedOn }).from(contributionPrompts).innerJoin(visits, eq(visits.id, contributionPrompts.visitId))
    .where(and(eq(contributionPrompts.visitId, visitId), eq(contributionPrompts.userId, userId), sql`${contributionPrompts.answer} IS NULL`)).get();
  if (!q || !Object.hasOwn(QUESTIONS, q.field)) return null;
  const weekday = weekdayOf(q.day);
  const slots = q.field === 'hours' ? await db.select({ opens: openingHours.opens, closes: openingHours.closes }).from(openingHours)
    .where(and(eq(openingHours.cafeId, q.cafeId), eq(openingHours.weekday, weekday))).orderBy(openingHours.opens) : [];
  if (q.field === 'hours' && !slots.length) return null;
  return { visitId, cafeId: q.cafeId, field: q.field as QuestionField, weekday, slots };
}
export type VisitQuestion = NonNullable<Awaited<ReturnType<typeof questionFor>>>;

/** Réponse au ticket : une seule, la première. Elle n'écrit rien sur la fiche et ne rapporte rien ; la rédaction la lit avec `contributions answers`. */
export async function answerQuestion(db: Db, userId: string, visitId: string, answer: (typeof ANSWERS)[number]): Promise<{ cafeId: string; field: string } | null> {
  const [row] = await db.update(contributionPrompts).set({ answer })
    .where(and(eq(contributionPrompts.visitId, visitId), eq(contributionPrompts.userId, userId), sql`${contributionPrompts.answer} IS NULL`))
    .returning({ cafeId: contributionPrompts.cafeId, field: contributionPrompts.field });
  return row ?? null;
}

// ── Conservation et compte ───────────────────────────────────────────────────

const listKeys = async (bucket: R2Bucket, prefix: string) => {
  const out: R2Object[] = [];
  let cursor: string | undefined;
  do {
    const page = await bucket.list({ prefix, cursor });
    out.push(...page.objects);
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  return out;
};

/** Chaque nuit : photos décidées depuis plus de 90 jours (comme les justificatifs des gérants), et fichiers sans proposition depuis un jour. */
export async function purgeContributionPhotos(db: Db, bucket: R2Bucket, now = new Date()): Promise<number> {
  const old = await db.select({ id: contributions.id, key: contributions.photoKey }).from(contributions)
    .where(and(isNotNull(contributions.photoKey), lt(contributions.decidedAt, new Date(+now - PROOF_RETENTION_MS))));
  for (const c of old) {
    await bucket.delete(c.key!);
    await db.update(contributions).set({ photoKey: null }).where(eq(contributions.id, c.id));
  }
  // Une photo publiée puis retirée de la fiche garde ses fichiers le temps de pouvoir revenir, pas plus.
  const gone = await db.select({ id: contributions.id, mediaId: cafeMedia.id, key: cafeMedia.r2Key }).from(contributions).innerJoin(cafeMedia, eq(cafeMedia.id, contributions.mediaId))
    .where(and(ne(contributions.status, 'accepted'), eq(cafeMedia.status, 'removed'), lt(contributions.decidedAt, new Date(+now - PROOF_RETENTION_MS))));
  for (const g of gone) {
    await deletePhoto(bucket, g.key);
    // Le lien disparaît : le nom part avec lui, sinon la suppression du compte ne le retrouverait plus.
    await db.batch([db.update(cafeMedia).set({ author: 'Un membre du guide' }).where(eq(cafeMedia.id, g.mediaId)), db.update(contributions).set({ mediaId: null }).where(eq(contributions.id, g.id))]);
  }
  const kept = new Set((await db.select({ key: contributions.photoKey }).from(contributions).where(isNotNull(contributions.photoKey))).map((r) => r.key));
  const orphans = (await listKeys(bucket, PHOTO_PREFIX)).filter((o) => !kept.has(o.key) && +now - +o.uploaded > 86_400_000).map((o) => o.key);
  for (let i = 0; i < orphans.length; i += 1000) await bucket.delete(orphans.slice(i, i + 1000));
  return old.length + orphans.length;
}

/** Suppression du compte : les photos privées partent, les propositions non publiées aussi ; ce qui est publié reste, sans nom ni mot du membre. */
export async function forgetContributor(db: Db, bucket: R2Bucket, userId: string): Promise<void> {
  const keys = (await listKeys(bucket, `${PHOTO_PREFIX}${userId}/`)).map((o) => o.key);
  if (keys.length) await bucket.delete(keys);
  const mine = eq(contributions.userId, userId);
  const withdrawn = await db.select({ key: cafeMedia.r2Key }).from(contributions).innerJoin(cafeMedia, eq(cafeMedia.id, contributions.mediaId)).where(and(mine, ne(contributions.status, 'accepted'), eq(cafeMedia.status, 'removed')));
  for (const w of withdrawn) await deletePhoto(bucket, w.key);
  await db.batch([
    db.update(cafeMedia).set({ author: 'Un membre du guide' }).where(sql`${cafeMedia.id} IN (SELECT ${contributions.mediaId} FROM ${contributions} WHERE ${mine} AND ${contributions.mediaId} IS NOT NULL)`),
    db.delete(contributions).where(and(mine, ne(contributions.status, 'accepted'))),
    db.update(contributions).set({ userId: null, clientKey: sql`${contributions.id}`, photoKey: null, memberReason: null, payload: sql`json_remove(${contributions.payload}, '$.text', '$.credit')` }).where(mine),
  ]);
}

/** Cafés d'une proposition possible, pour le formulaire : le café consulté, jamais l'ensemble de ses adresses. */
export const listedCafe = (db: Db, id: string) => db.select({ id: cafes.id, slug: cafes.slug, name: cafes.name, address: cafes.address, postalCode: cafes.postalCode, status: cafes.status, website: cafes.website, tags: cafes.tags, specialties: cafes.specialties, city: cities.nameFr, citySlug: cities.slug, country: countries.slug })
  .from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).innerJoin(countries, eq(countries.id, cities.countryId))
  .where(and(eq(cafes.id, id), inArray(cafes.status, [...VISIBLE_STATUS]), eq(cities.status, 'published'))).get();

/** Ce qu'on peut corriger sur une fiche, dans l'ordre proposé. Un nouveau café se propose sans fiche. */
export const CAFE_KINDS = ['hours', 'exception', 'closure', 'address', 'attribute', 'photo', 'other'] as const satisfies readonly ContributionKind[];
export const hasAttribute = (cafe: { tags: string[]; specialties: string[] }, a: Attribute) => (cafe[ATTRIBUTES[a].column] as string[]).includes(ATTRIBUTES[a].value);
export const formHours = (db: Db, cafeId: string) => db.select({ weekday: openingHours.weekday, opens: openingHours.opens, closes: openingHours.closes }).from(openingHours).where(eq(openingHours.cafeId, cafeId)).orderBy(openingHours.weekday, openingHours.opens);
/** La fiche qu'une proposition corrige, avec ses horaires. */
export async function formCafe(db: Db, id: string) {
  const cafe = await listedCafe(db, id);
  return cafe && { ...cafe, hours: await formHours(db, id) };
}
