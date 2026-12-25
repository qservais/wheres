// Offres des cafés contre des woffees. Prix, stock et dates d'une offre créée ne changent pas : ils engagent les bons déjà échangés. On l'arrête et on en crée une autre.
import { and, eq, sql } from 'drizzle-orm';
import type { Db } from '../../db/client';
import { cafes, OFFER_STATUS, offers } from '../../db/schema';
import { OpsError, resolveCafe } from '../cafe-ops';
import { brusselsMidnight } from '../../lib/offers';
import { context, need } from './cafes';
import type { Args, Operation, Row } from './engine';

type Status = (typeof OFFER_STATUS)[number];
const whole = (v: string | undefined, name: string, min: number) => { const t = need(v, name), n = Number(t); if (!/^\d{1,6}$/.test(t) || n < min) throw new OpsError(`--${name} attend un nombre entier, au moins ${min}.`); return n; };
const status = (v: string) => { if (!OFFER_STATUS.includes(v as Status)) throw new OpsError(`Statut invalide : ${v} (${OFFER_STATUS.join(', ')})`); return v as Status; };
const text = (v: string, name: string, max: number) => { const t = v.trim(); if (t.length > max || t.includes('—')) throw new OpsError(`--${name} : ${max} caractères au plus, sans tiret cadratin.`); return t; };

/** Minuit en Belgique ce jour-là, `plus` jours après. */
export function midnight(day: string | undefined, name: string, plus = 0): number | null {
  if (day === undefined) return null;
  const utc = Date.parse(`${day}T00:00:00Z`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day) || Number.isNaN(utc) || new Date(utc).toISOString().slice(0, 10) !== day) throw new OpsError(`--${name} attend une date, par exemple 2027-01-15.`);
  return brusselsMidnight(day, plus);
}
async function idFor(cafeId: string, parts: unknown[]) {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(JSON.stringify(parts)));
  return `${cafeId}-${[...new Uint8Array(hash)].slice(0, 8).map((b) => b.toString(16).padStart(2, '0')).join('')}`;
}
/** Des nombres, jamais un membre. Un bon d'avant les règles par offre (`title` vide) expire avec elle. */
const bons = sql<number>`(SELECT COUNT(*) FROM redemptions r WHERE r.offer_id = ${offers.id})`;
const open = (now: Date) => sql<number | null>`CASE WHEN ${offers.counterCode} IS NOT NULL THEN NULL ELSE (SELECT COUNT(*) FROM redemptions r WHERE r.offer_id = ${offers.id} AND r.used_at IS NULL AND COALESCE(CASE WHEN r.title IS NULL THEN ${offers.endsAt} ELSE r.expires_at END, ${+now} + 1) > ${+now}) END`;

/** `bonsAUtiliser` vaut null avec un code fixe au comptoir : leur usage n'est pas suivi. */
export async function offres(db: Db, args: Args, now = new Date()) {
  const cafe = args.cafe ? await resolveCafe(db, args.cafe) : null;
  const rows = await db.select({
    id: offers.id, cafe: cafes.slug, titre: offers.title, description: offers.description, prix: offers.cost, stock: offers.stock, debut: offers.startsAt, fin: offers.endsAt, statut: offers.status, validite: offers.validityDays, delai: offers.cooldownDays, uneFois: offers.once, bons, bonsAUtiliser: open(now),
  }).from(offers).innerJoin(cafes, eq(cafes.id, offers.cafeId)).where(and(cafe ? eq(offers.cafeId, cafe.id) : undefined, args.statut ? eq(offers.status, status(args.statut)) : undefined)).orderBy(cafes.slug, offers.id);
  return { offres: rows.length, liste: rows };
}

const creer: Operation = {
  name: 'offre creer', usage: `offre creer --cafe <slug> --titre "…" --prix <woffees> --stock <n> [--description "…"] [--debut 2027-01-01] [--fin 2027-01-31] [--validite 30] [--delai 30|vie] [--statut ${OFFER_STATUS.join('|')}]   (fin de vente comprise ; validité et délai en jours, 30 par défaut)`,
  options: ['cafe', 'titre', 'prix', 'stock', 'description', 'debut', 'fin', 'validite', 'delai', 'statut'], sensitive: true,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), title = text(need(args.titre, 'titre'), 'titre', 80), description = text(args.description ?? '', 'description', 300) || null;
    const cost = whole(args.prix, 'prix', 1), stock = whole(args.stock, 'stock', 0), starts = midnight(args.debut, 'debut'), ends = midnight(args.fin, 'fin', 1), state = status(args.statut ?? 'active'), c = await context(db, cafe);
    const once = args.delai === 'vie', validity = whole(args.validite ?? '30', 'validite', 1), cooldown = once ? null : whole(args.delai ?? '30', 'delai', 1);
    if (validity > 365 || (cooldown ?? 0) > 365) throw new OpsError('--validite et --delai : 365 jours au plus.');
    if (cooldown !== null && cooldown < validity) throw new OpsError('--delai ne peut pas être plus court que --validite : un bon encore à utiliser empêche d’en reprendre un.');
    if (ends !== null && ends <= Math.max(starts ?? 0, +now)) throw new OpsError('--fin doit suivre le début et ne pas être passée.');
    const id = await idFor(cafe.id, [title, description, cost, stock, starts, ends, validity, cooldown, once]);
    if (await db.select({ id: offers.id }).from(offers).where(eq(offers.id, id)).get()) throw new OpsError(`Cette offre existe déjà : ${id}. Arrêtée : rouvre-la avec « offre statut ». Épuisée : change le titre ou le stock, même d’un seul.`);
    const twin = await db.select({ id: offers.id }).from(offers).where(and(eq(offers.cafeId, cafe.id), eq(offers.title, title), eq(offers.status, 'active'))).get();
    return {
      action: 'offer.create', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : nouvelle offre « ${title} »`, payload: { offre: id },
      patches: [{ table: 'offers', key: { id }, before: null, after: { cafe_id: cafe.id, title, description, cost, stock, starts_at: starts, ends_at: ends, validity_days: validity, cooldown_days: cooldown, once: once ? 1 : 0, status: state } }],
      effects: [`Un bon sert ${validity} jours après l’échange. ${once ? 'Une seule fois par membre, pour toujours.' : `Un à la fois, puis un nouveau après ${cooldown} jours.`} Rien n’est rendu à l’expiration.`, 'Prix, stock, dates et règles ne changeront plus : pour les changer, arrêter l’offre et en créer une autre.'], ...c,
      warnings: [...c.warnings, ...(twin ? [`Une offre du même titre est déjà active : ${twin.id}. Arrête-la si celle-ci la remplace.`] : []), ...(cafe.status !== 'published' ? ['Ce café n’est pas ouvert dans le guide : l’offre ne s’affichera pas.'] : []), ...(stock === 0 ? ['Stock à zéro : l’offre s’affichera épuisée.'] : [])],
    };
  },
};

async function find(db: Db, ref: string | undefined) {
  const o = await db.select().from(offers).where(eq(offers.id, need(ref, 'offre'))).get();
  if (!o) throw new OpsError(`Offre introuvable : ${ref}`);
  const cafe = await resolveCafe(db, o.cafeId), c = await context(db, cafe);
  return { o, cafe, c, base: { entity: 'cafe', entityId: cafe.id, payload: { offre: o.id }, ...c } };
}
const corriger: Operation = {
  name: 'offre corriger', usage: 'offre corriger --offre <id> [--titre "…"] [--description "…"]   (--description "" la retire)', options: ['offre', 'titre', 'description'], sensitive: true,
  async plan(db, args) {
    const { o, cafe, base } = await find(db, args.offre), after: Row = {};
    if (args.titre !== undefined) after.title = text(need(args.titre, 'titre'), 'titre', 80);
    if (args.description !== undefined) after.description = text(args.description, 'description', 300) || null;
    if (!Object.keys(after).length) throw new OpsError('--titre ou --description est requis');
    return { ...base, action: 'offer.update', title: `${cafe.name} : texte de l’offre « ${o.title} »`, patches: [{ table: 'offers', key: { id: o.id }, before: { title: o.title, description: o.description }, after: { title: o.title, description: o.description, ...after } }] };
  },
};
const statut: Operation = {
  name: 'offre statut', usage: `offre statut --offre <id> --statut ${OFFER_STATUS.join('|')}   (archived : arrêtée)`, options: ['offre', 'statut'], sensitive: true,
  async plan(db, args, now) {
    const { o, cafe, base } = await find(db, args.offre), to = status(need(args.statut, 'statut')), left = (await offres(db, { cafe: cafe.id }, now)).liste.find((x) => x.id === o.id)!.bonsAUtiliser;
    return {
      ...base, action: 'offer.set_status', title: `${cafe.name} : offre « ${o.title} », ${o.status} → ${to}`, patches: [{ table: 'offers', key: { id: o.id }, before: { status: o.status }, after: { status: to } }],
      effects: [left === null ? 'Code fixe au comptoir : l’usage des bons n’est pas suivi. Ceux déjà échangés restent valables.' : `Bons déjà échangés et encore à utiliser : ${left}. Ils restent valables${o.validityDays ? ' jusqu’à leur propre échéance' : o.endsAt ? ' jusqu’à la fin de l’offre' : ''}.`],
    };
  },
};
export const OFFRE_OPS: readonly Operation[] = [creer, corriger, statut];
