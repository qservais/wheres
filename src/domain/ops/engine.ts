// Moteur des opérations de gestion : simuler, exécuter, annuler. Il ne connaît ni le terminal ni le web (conception :
// docs/superpowers/specs/2026-12-24-gestion-conversationnelle-design.md). Une opération rend des lignes « avant / après » ;
// le contrôle de l'état lu, les écritures, l'historique et l'annulation s'en déduisent, dans une seule transaction.
import { and, desc, eq, gte, inArray, isNotNull, ne, sql, type SQL } from 'drizzle-orm';
import { SQLiteAsyncDialect } from 'drizzle-orm/sqlite-core';
import type { Db } from '../../db/client';
import { auditLog, cafeMedia, contributions } from '../../db/schema';
import { OPS_ACTOR } from '../audit';
import { OpsError, resolveCafe } from '../cafe-ops';
import { heldStill, isClaimed } from '../claims';
import { wholeNumber } from './limits';

type Value = string | number | null;
export type Row = Record<string, Value>;
/** Une ligne touchée, en valeurs brutes de la base. `before` absent : création. `after` absent : suppression. Sinon, seules les colonnes changées. */
export interface Patch { table: string; key: Row; before: Row | null; after: Row | null }
export type Args = Record<string, string | undefined>;
export type Channel = 'mac' | 'gestion' | 'mcp';

export interface Plan {
  /** Nom écrit dans l'historique, par exemple `cafe.set_status`. */
  action: string; entity: string; entityId: string; title: string;
  patches: Patch[];
  /** Écritures qui ne s'annulent pas (une date de première publication). Faites seulement s'il y a un changement. */
  also?: SQL[];
  payload?: unknown;
  sensitive?: boolean;
  effects?: string[]; warnings?: string[]; pages?: string[];
  undoes?: string;
  /** Tenue par un gérant au moment de préparer. Obligatoire pour une fiche : l'écriture s'arrête si cela a changé. */
  held?: boolean;
  /** Ce qui doit rester vrai au-delà des lignes touchées, revérifié dans la transaction. */
  guards?: SQL[];
  /** Rien à changer dans le guide, mais une décision à garder dans l'historique. */
  journal?: boolean;
}
export interface Operation { name: string; usage: string; options: readonly string[]; sensitive: boolean; plan(db: Db, args: Args, now: Date): Promise<Plan> }

/** Tables que le moteur peut écrire : l'éditorial seulement, jamais un membre ni sa progression. `updated_at` suit pour les cafés. */
const TABLES = ['cafes', 'opening_hours', 'opening_exceptions', 'cafe_media', 'field_sources', 'collection_items', 'offers', 'place_links', 'cafe_groups', 'cafe_group_members'];
const id = (name: string) => { if (!/^[a-z][a-z0-9_]*$/.test(name)) throw new OpsError(`Colonne invalide : ${name}`); return sql.identifier(name); };
const table = (p: Patch) => { if (!TABLES.includes(p.table)) throw new OpsError(`Table interdite : ${p.table}`); return id(p.table); };
const all = (row: Row) => sql.join(Object.entries(row).map(([c, v]) => sql`${id(c)} IS ${v}`), sql` AND `);
const stable = (v: unknown): string => JSON.stringify(v, (_, x) => (x && typeof x === 'object' && !Array.isArray(x) ? Object.fromEntries(Object.entries(x).sort(([a], [b]) => (a < b ? -1 : 1))) : x));

const holds = (p: Patch) => (p.before ? sql`EXISTS (SELECT 1 FROM ${table(p)} WHERE ${all({ ...p.key, ...p.before })})` : sql`NOT EXISTS (SELECT 1 FROM ${table(p)} WHERE ${all(p.key)})`);
/** Arrête toute la transaction si la ligne n'est plus celle qui a été lue : `json()` refuse un texte qui n'en est pas. */
const must = (ok: SQL) => sql`SELECT CASE WHEN ${ok} THEN 1 ELSE json('perime') END`;
function write(p: Patch, now: Date): SQL {
  if (!p.after) return sql`DELETE FROM ${table(p)} WHERE ${all(p.key)}`;
  if (!p.before) {
    const row = { ...p.key, ...p.after };
    return sql`INSERT INTO ${table(p)} (${sql.join(Object.keys(row).map(id), sql`, `)}) VALUES (${sql.join(Object.values(row).map((v) => sql`${v}`), sql`, `)})`;
  }
  const set = Object.entries({ ...p.after, ...(p.table === 'cafes' ? { updated_at: +now } : {}) });
  return sql`UPDATE ${table(p)} SET ${sql.join(set.map(([c, v]) => sql`${id(c)} = ${v}`), sql`, `)} WHERE ${all(p.key)}`;
}

/** Seules les colonnes qui changent vraiment ; une ligne déjà en place disparaît du plan. */
function changed(patches: Patch[]): Patch[] {
  return patches.flatMap((p) => {
    if (!p.before || !p.after) return p.before || p.after ? [p] : [];
    const cols = Object.keys(p.after).filter((c) => p.after![c] !== (p.before![c] ?? null));
    const pick = (r: Row) => Object.fromEntries(cols.map((c) => [c, r[c] ?? null]));
    return cols.length ? [{ ...p, before: pick(p.before), after: pick(p.after) }] : [];
  });
}

/** Tout ce que Quentin a vu : la demande, la base visée, les lignes, la sensibilité, la présence d'un gérant et les avertissements. Un gérant arrivé ou parti depuis rend donc le code caduc, même si l'opération était déjà sensible. */
async function digest(nonce: string, name: string, args: Args, patches: Patch[], seen: { target?: string; sensible: boolean; held?: boolean; warnings?: string[] }) {
  const given = Object.fromEntries(Object.entries(args).filter(([, v]) => v !== undefined));
  return codeFor(nonce, [name, given, patches, seen.target ?? 'dev', seen.sensible, seen.held ?? null, seen.warnings ?? []]);
}
async function codeFor(nonce: string, seen: unknown) {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(stable([nonce, ...(seen as unknown[])])));
  return `${nonce}-${[...new Uint8Array(hash)].slice(0, 4).map((b) => b.toString(16).padStart(2, '0')).join('')}`;
}
const nonce = () => crypto.randomUUID().slice(0, 4);

/** La même confirmation, pour les commandes qui n'ont pas encore rejoint le moteur : sans code, montre et n'écrit rien ; avec le code, relit, compare, puis exécute. */
export async function confirmed(asked: unknown, code: string | undefined, show: () => Promise<unknown>, act: () => Promise<unknown>) {
  const seen = await show();
  if (!code) return { montre: seen, sensible: true, applique: false, code: await codeFor(nonce(), [asked, seen]) };
  if (await codeFor(code.split('-')[0], [asked, seen]) !== code) throw new OpsError('Ce code ne correspond pas : quelque chose a changé, ou la demande n’est plus la même. Rien n’a été écrit : refais la simulation.');
  return act();
}

type Side = { table: string; key: Row; row: Row | null }[];
const side = (patches: Patch[], k: 'before' | 'after'): Side => patches.map((p) => ({ table: p.table, key: p.key, row: p[k] }));

export interface Outcome {
  operation: string; quoi: string; avant: Side; apres: Side;
  effets: string[]; avertissements: string[]; pages: string[];
  sensible: boolean; inchange: boolean; applique: boolean;
  /** À recopier après « confirmer » : ne vaut que pour cette opération, ces valeurs et cet état. */
  code?: string;
  /** Identifiant dans l'historique, pour annuler. */
  historique?: string;
}
const outcome = (op: Operation, plan: Plan, patches: Patch[], sensible: boolean): Outcome => ({
  operation: op.name, quoi: plan.title, avant: side(patches, 'before'), apres: side(patches, 'after'), effets: plan.effects ?? [], avertissements: plan.warnings ?? [],
  pages: plan.pages ?? [], sensible, inchange: !patches.length && !plan.journal, applique: false,
});

/** Montre ce qui changerait. N'écrit rien. */
export async function simulate(db: Db, op: Operation, args: Args, target?: string, now = new Date()): Promise<Outcome> {
  const plan = await op.plan(db, args, now), patches = changed(plan.patches), sensible = op.sensitive || !!plan.sensitive;
  const out = outcome(op, plan, patches, sensible);
  return sensible && patches.length ? { ...out, code: await digest(nonce(), op.name, args, patches, { target, sensible, held: plan.held, warnings: plan.warnings }) } : out;
}

export interface ExecuteOptions { actor?: string; channel: Channel; /** Base visée, la même qu'à la simulation. */ target?: string; code?: string; /** L'appelant a sa propre confirmation. */ confirmed?: boolean }

/** Exécute, avec sa ligne d'historique, ou n'écrit rien. Déjà en place : ne fait rien et n'ajoute rien à l'historique. */
export async function execute(db: Db, op: Operation, args: Args, o: ExecuteOptions, now = new Date()): Promise<Outcome> {
  const plan = await op.plan(db, args, now), patches = changed(plan.patches), sensible = op.sensitive || !!plan.sensitive;
  const out = outcome(op, plan, patches, sensible);
  if (out.inchange) return out;
  if (o.code || (sensible && !o.confirmed)) {
    if (!o.code) throw new OpsError('Opération sensible : lance d’abord la simulation, montre-la, puis confirme avec son code.');
    if (await digest(o.code.split('-')[0], op.name, args, patches, { target: o.target, sensible, held: plan.held, warnings: plan.warnings }) !== o.code) throw new OpsError('Ce code ne correspond pas : la fiche a changé, ou la demande n’est plus la même. Refais la simulation.');
  }
  if (plan.entity === 'cafe' && plan.held === undefined) throw new Error(`« ${op.name} » ne dit pas si la fiche est tenue par un gérant.`);
  const key = crypto.randomUUID();
  // Directement par D1 : le `batch` de Drizzle ne sait pas lier les paramètres d'une requête `sql` brute.
  const dialect = new SQLiteAsyncDialect(), bind = (q: { sql: string; params: unknown[] }) => db.$client.prepare(q.sql).bind(...q.params), run = (q: SQL) => bind(dialect.sqlToQuery(q));
  const writes = [
    ...(plan.held === undefined ? [] : [run(must(heldStill(plan.entityId, plan.held)))]),
    ...patches.map((p) => run(must(holds(p)))),
    ...(plan.guards ?? []).map((g) => run(must(g))),
    bind(db.insert(auditLog).values({
      id: key, actorId: o.actor ?? OPS_ACTOR, action: plan.action, entity: plan.entity, entityId: plan.entityId, payload: { ...(plan.payload as object), ...(sensible ? { sensible: true } : {}) }, createdAt: now,
      opKey: o.code ?? key, channel: o.channel, before: side(patches, 'before'), after: side(patches, 'after'), undoes: plan.undoes ?? null,
    }).toSQL()),
    ...[...patches.filter((p) => !p.after), ...patches.filter((p) => p.after)].map((p) => run(write(p, now))),
    ...(plan.also ?? []).map(run),
  ];
  try { await db.$client.batch(writes); } catch (e) {
    const text = `${e instanceof Error ? `${e.message} ${(e.cause as Error | undefined)?.message ?? ''}` : e}`;
    if (/malformed JSON/i.test(text)) throw new OpsError('La fiche a changé entre-temps. Rien n’a été écrit : refais la simulation.');
    if (/audit_log\.op_key/.test(text)) throw new OpsError('Cette confirmation a déjà servi. Rien n’a été écrit.');
    if (/audit_log\.undoes/.test(text)) throw new OpsError('Cette opération est déjà annulée. Rien n’a été écrit.');
    throw e;
  }
  return { ...out, applique: true, historique: key };
}

const cells = (rows: Side) => rows.flatMap((r) => (r.row && Object.keys(r.row).length ? Object.keys(r.row) : ['*']).map((c) => [`${r.table} ${stable(r.key)}`, c] as const));
/** Une opération plus récente, encore en place, qui a touché une de ces cases. La valeur peut être revenue la même : l'annulation déferait quand même ce choix. */
export async function changedSince(db: Db, entity: string, entityId: string, since: Date, touched: readonly (readonly [string, string])[], except?: string) {
  const rows = await db.select().from(auditLog).where(and(eq(auditLog.entity, entity), eq(auditLog.entityId, entityId), gte(auditLog.createdAt, since), isNotNull(auditLog.before), except ? ne(auditLog.id, except) : undefined));
  const by = new Map(rows.filter((r) => r.undoes).map((r) => [r.undoes!, r.id])), gone = (rowId: string): boolean => by.has(rowId) && !gone(by.get(rowId)!), ids = new Set(rows.map((r) => r.id));
  return rows.find((r) => !gone(r.id) && !(r.undoes && ids.has(r.undoes)) && Array.isArray(r.after)
    && cells(r.after as Side).some(([row, col]) => touched.some(([a, b]) => a === row && (b === col || b === '*' || col === '*'))));
}
export const cell = (table: string, key: Row, col: string) => [`${table} ${stable(key)}`, col] as const;

/** Créneaux d'un jour, « 08:00-12:00,13:30-17:00 », ou null. L'annulation compare la journée entière : une ligne de plus la rendrait fausse. */
export const dayIs = (cafeId: string, weekday: number, slots: string | null) => sql`(SELECT group_concat(x) FROM (SELECT opens || '-' || closes AS x FROM opening_hours WHERE cafe_id = ${cafeId} AND weekday = ${weekday} ORDER BY opens)) IS ${slots}`;
export type Days = Record<string, string | null>;
/** Une seule ligne par café et par date. */
export const dateFree = (cafeId: unknown, date: unknown) => sql`NOT EXISTS (SELECT 1 FROM opening_exceptions WHERE cafe_id = ${cafeId} AND date = ${date})`;

/** Une photo masquée peut-elle revenir ? Non si ses fichiers sont effacés, ni si la proposition du membre n'est plus validée : elle se reprend alors depuis la proposition. */
export async function canReturn(db: Db, mediaId: string) {
  const m = await db.select({ erased: cafeMedia.erased, platform: cafeMedia.platform, state: contributions.status }).from(cafeMedia).leftJoin(contributions, eq(contributions.mediaId, cafeMedia.id)).where(eq(cafeMedia.id, mediaId)).get();
  if (m?.erased) throw new OpsError('Cette photo est effacée pour de bon : elle ne peut plus revenir.');
  if (m?.platform === 'membre' && m.state !== 'accepted') throw new OpsError('Photo d’un membre dont la proposition n’est plus validée : elle ne revient que par sa proposition.');
}

/** Annule une seule opération. Refuse si la fiche a changé depuis : un changement plus récent n'est jamais écrasé. */
export const annuler: Operation = {
  name: 'annuler', usage: 'annuler --id <historique>', options: ['id'], sensitive: false,
  async plan(db, args) {
    if (!args.id) throw new OpsError('--id est requis : l’identifiant donné par « historique ».');
    const h = await db.select().from(auditLog).where(eq(auditLog.id, args.id)).get();
    if (!h) throw new OpsError(`Introuvable dans l’historique : ${args.id}`);
    if (!Array.isArray(h.before) || !Array.isArray(h.after)) throw new OpsError(`« ${h.action} » ne s’annule pas ici${h.entity === 'contribution' ? ' : annule la proposition elle-même' : ' : cette ligne ne garde pas l’état d’avant'}.`);
    if (await db.select({ id: auditLog.id }).from(auditLog).where(eq(auditLog.undoes, h.id)).get()) throw new OpsError('Cette opération est déjà annulée.');
    const was = h.before as Side, became = h.after as Side;
    // Supprimer une fiche ou une offre emporterait les visites, les avis ou les bons des membres.
    if (became.some((b, i) => !was[i].row && ['cafes', 'offers'].includes(b.table))) throw new OpsError(h.action === 'offer.create' ? 'Une offre ne se supprime pas : arrête-la avec « offre statut ».' : 'Une fiche ne se supprime pas : laisse-la en brouillon, elle est invisible, ou corrige-la avec « cafe champ ».');
    const patches: Patch[] = became.map((b, i) => ({ table: b.table, key: b.key, before: b.row, after: was[i].row }));
    for (const p of patches) {
      const cols = Object.keys(p.before ?? p.after ?? {});
      const found = await db.get<Row>(sql`SELECT ${cols.length ? sql.join(cols.map(id), sql`, `) : sql`1 AS la`} FROM ${table(p)} WHERE ${all(p.key)}`) ?? null;
      const now = found && !cols.length ? {} : found;
      if (stable(now) !== stable(p.before)) throw new OpsError(`La fiche a changé depuis cette opération.\nAprès l’opération : ${stable(p.before)}\nMaintenant : ${stable(now)}\nAnnuler écraserait ce changement : corrige plutôt la valeur voulue.`);
    }
    for (const p of patches) if (p.table === 'cafe_media' && (p.after?.status === 'active' || p.after?.erased === 0)) await canReturn(db, String(p.key.id));
    const days = (h.payload as { jours?: { avant: Days; apres: Days } } | null)?.jours, checks: { ok: SQL; why: string }[] = [
      ...Object.entries(days?.apres ?? {}).map(([d, s]) => ({ ok: dayIs(h.entityId!, +d, s), why: 'Les horaires de ce jour ont changé depuis : donne plutôt les bons avec « cafe horaires ».' })),
      ...patches.filter((p) => p.table === 'opening_exceptions' && !p.before).map((p) => ({ ok: dateFree(p.after!.cafe_id, p.after!.date), why: 'Cette date a été remplie depuis : corrige-la avec « cafe date ».' })),
      ...patches.filter((p) => p.table === 'cafe_groups' && !p.after).map((p) => ({ ok: sql`NOT EXISTS (SELECT 1 FROM cafe_group_members WHERE group_id = ${p.key.id} AND cafe_id <> ${h.entityId})`, why: 'D’autres adresses ont rejoint cette enseigne : retire seulement celle-ci avec « cafe enseigne --retirer oui ».' })),
    ];
    for (const c of checks) if (!(await db.get<{ ok: number }>(sql`SELECT ${c.ok} AS ok`))?.ok) throw new OpsError(c.why);
    const touched = cells(became), later = h.entityId ? await changedSince(db, h.entity, h.entityId, h.createdAt, touched, h.id) : undefined;
    if (later) throw new OpsError(`Une opération plus récente a touché la même donnée (${later.action}, ${later.id}). Annule d’abord celle-là, ou corrige la valeur voulue.`);
    if (h.entity === 'cafe' && touched.some(([row, col]) => row.startsWith('cafes ') && col === 'status') && await db.$count(contributions, and(eq(contributions.cafeId, h.entityId!), eq(contributions.kind, 'closure'), inArray(contributions.status, ['accepted', 'cancelled']), gte(contributions.decidedAt, h.createdAt)))) throw new OpsError('Une proposition de membre a changé ce statut depuis. Choisis le statut voulu plutôt que d’annuler.');
    const held = h.entity === 'cafe' ? await isClaimed(db, h.entityId!) : undefined;
    return { held, journal: !became.length, action: 'operation.annuler', entity: h.entity, entityId: h.entityId ?? h.id, title: `Annuler « ${h.action} » du ${h.createdAt.toISOString().slice(0, 16).replace('T', ' ')} UTC`, patches, guards: checks.map((c) => c.ok), payload: { de: h.action, ...(days ? { jours: { avant: days.apres, apres: days.avant } } : {}) }, sensitive: !!(h.payload as { sensible?: boolean } | null)?.sensible || !!held, ...(held ? { warnings: ['Fiche tenue par son gérant : préviens-le.'] } : {}), undoes: h.id };
  },
};

/** Les dernières modifications, les plus récentes d'abord. `annulable` : l'état d'avant est gardé et rien ne l'a déjà annulée. */
export async function history(db: Db, f: { cafe?: string; limit: number }) {
  const limit = wholeNumber(f.limit, 90, 'limite');
  const cafe = f.cafe ? await resolveCafe(db, f.cafe) : null;
  const rows = await db.select().from(auditLog).where(cafe ? and(eq(auditLog.entity, 'cafe'), eq(auditLog.entityId, cafe.id)) : undefined).orderBy(desc(auditLog.createdAt)).limit(limit);
  const undone = rows.length ? new Set((await db.select({ of: auditLog.undoes }).from(auditLog).where(inArray(auditLog.undoes, rows.map((r) => r.id)))).map((r) => r.of)) : new Set();
  return rows.map((r) => ({
    id: r.id, quand: r.createdAt.toISOString(), par: r.actorId, porte: r.channel, action: r.action, sur: `${r.entity} ${r.entityId ?? ''}`.trim(),
    ...(Array.isArray(r.before) && r.before.length ? { avant: r.before, apres: r.after } : { detail: r.payload }), annulable: Array.isArray(r.before) && !undone.has(r.id), ...(r.undoes ? { annule: r.undoes } : {}),
  }));
}
