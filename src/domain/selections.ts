// Sélections éditoriales de l'Accueil : ce que la rédaction écrit et ce que les lecteurs reçoivent. Les règles de choix sont dans src/lib/selections.ts.
// Rien ici ne modifie une fiche, son classement ou une page de thème.
import { and, asc, desc, eq, gt, isNull, ne, or, sql, type SQL } from 'drizzle-orm';
import type { Db } from '../db/client';
import { auditLog, cities, countries, selections } from '../db/schema';
import { enClair } from '../lib/heure-ville';
import { chevauche, decale, EPINGLES_MAX, INTRO_MAX, MIN_LIBRE, LIBRE_MAX, REFUS, refus, themeOf, TITRE_MAX, type Edition, type SelCafe } from '../lib/selections';

export type SelectionRow = typeof selections.$inferSelect;
/** Un refus que la rédaction peut lire. `conflit` : la sélection qui occupe déjà le créneau, et un créneau libre à lui proposer. */
export class SelectionError extends Error {
  constructor(message: string, readonly conflit?: { id: string; title: string; startsAt: Date; endsAt: Date | null; propose: { startsAt: Date; endsAt: Date | null } | null }) { super(message); }
}

const edition = (r: SelectionRow): Edition => ({ id: r.id, theme: r.theme, title: r.title, intro: r.intro, pinned: r.pinned, excluded: r.excluded, featured: r.featured, startsAt: r.startsAt, endsAt: r.endsAt });
export type Etat = 'draft' | 'planned' | 'live' | 'over' | 'withdrawn';
/** L'état se lit à l'heure qu'il est : rien n'a besoin de passer pour qu'une sélection commence ou finisse. */
export const etat = (r: Pick<SelectionRow, 'status' | 'startsAt' | 'endsAt'>, now: Date): Etat =>
  r.status !== 'published' ? r.status : !r.startsAt || r.startsAt > now ? 'planned' : r.endsAt && r.endsAt <= now ? 'over' : 'live';

/** La sélection à l'affiche dans une ville, et le prochain moment où la réponse change. Jamais un brouillon. */
export async function aLAffiche(db: Db, cityId: string, now: Date): Promise<{ edition: Edition | null; next: Date | null }> {
  const rows = await db.select().from(selections)
    .where(and(eq(selections.cityId, cityId), eq(selections.status, 'published'), or(isNull(selections.endsAt), gt(selections.endsAt, now)))).orderBy(asc(selections.startsAt));
  const live = rows.find((r) => etat(r, now) === 'live'), planned = rows.find((r) => etat(r, now) === 'planned');
  const next = [live?.endsAt, planned?.startsAt].filter((d): d is Date => !!d).sort((a, b) => +a - +b)[0] ?? null;
  return { edition: live ? edition(live) : null, next };
}
/** Durée de cache partagé : cinq minutes au plus, et jamais au-delà du prochain changement. */
export const cacheJusqua = (next: Date | null, now: Date) => `public, s-maxage=${next ? Math.max(0, Math.min(300, Math.floor((+next - +now) / 1000))) : 300}`;

/** Page publique d'un dossier : à l'affiche seulement. Programmé, fini, retiré ou brouillon : null. */
export async function editionPublique(db: Db, cityId: string, id: string, now: Date) {
  const r = await db.select().from(selections).where(and(eq(selections.id, id), eq(selections.cityId, cityId))).get();
  return r && etat(r, now) === 'live' ? edition(r) : null;
}

const cols = { row: selections, citySlug: cities.slug, cityName: cities.nameFr, countrySlug: countries.slug, timezone: cities.timezone };
const joined = (db: Db) => db.select(cols).from(selections).innerJoin(cities, eq(cities.id, selections.cityId)).innerJoin(countries, eq(countries.id, cities.countryId));
/** Toutes les sélections, pour la Gestion : les plus récemment touchées d'abord. */
export const listeSelections = (db: Db, cityId?: string) => joined(db).where(cityId ? eq(selections.cityId, cityId) : undefined).orderBy(desc(selections.updatedAt)).limit(200);
export const lireSelection = async (db: Db, id: string) => (await joined(db).where(eq(selections.id, id)).get()) ?? null;
export const historique = (db: Db, id: string) => db.select({ at: auditLog.createdAt, action: auditLog.action, actor: auditLog.actorId, payload: auditLog.payload, before: auditLog.before }).from(auditLog)
  .where(and(eq(auditLog.entity, 'selection'), eq(auditLog.entityId, id))).orderBy(desc(auditLog.createdAt)).limit(50);

export interface Saisie { theme: string | null; title: string; intro: string | null; pinned: string[]; excluded: string[]; featured: boolean }
/** Contrôle la saisie. `cafes` : ceux de la ville, et d'elle seule. */
export function controler(s: Saisie, cafes: SelCafe[], day: string): Saisie {
  const title = s.title.replace(/\s+/g, ' ').trim(), intro = s.intro?.replace(/\s+/g, ' ').trim() || null, theme = themeOf(s.theme);
  if (!title) throw new SelectionError('Donne un titre à la sélection.');
  if ([...title].length > TITRE_MAX) throw new SelectionError(`Le titre dépasse ${TITRE_MAX} caractères.`);
  if (intro && [...intro].length > INTRO_MAX) throw new SelectionError(`L’introduction dépasse ${INTRO_MAX} caractères.`);
  if (s.theme && !theme) throw new SelectionError('Ce thème n’existe pas.');
  if (new Set(s.pinned).size !== s.pinned.length) throw new SelectionError('La même adresse est épinglée deux fois.');
  if (s.pinned.some((id) => s.excluded.includes(id))) throw new SelectionError('Une adresse ne peut pas être à la fois épinglée et écartée.');
  if (theme && s.pinned.length > EPINGLES_MAX) throw new SelectionError(`Deux adresses épinglées au plus : le thème complète la liste.`);
  if (!theme && (s.pinned.length < MIN_LIBRE || s.pinned.length > LIBRE_MAX)) throw new SelectionError(`Un dossier libre compte de ${MIN_LIBRE} à ${LIBRE_MAX} adresses.`);
  for (const id of s.pinned) {
    const c = cafes.find((x) => x.id === id), no = refus(theme, c, day);
    if (no) throw new SelectionError(`${c?.name ?? 'Une adresse'} : ${REFUS[no].charAt(0).toLowerCase()}${REFUS[no].slice(1)}`);
  }
  return { theme: theme?.slug ?? null, title, intro, pinned: s.pinned, excluded: [...new Set(s.excluded)].filter((id) => cafes.some((c) => c.id === id)), featured: s.featured };
}

// Le journal et l'écriture partent dans le même lot. Si la condition n'est plus vraie, l'action du journal est nulle, sa contrainte refuse et rien n'est écrit.
const journal = (db: Db, actor: string, ok: SQL, action: string, id: string, now: Date, payload: unknown, before: unknown = null) => db.insert(auditLog)
  .select(sql`SELECT ${crypto.randomUUID()}, ${actor}, CASE WHEN ${ok} THEN ${`selection.${action}`} END, 'selection', ${id}, ${JSON.stringify(payload)}, ${+now}, NULL, 'gestion', ${before === null ? null : JSON.stringify(before)}, NULL, NULL`);
const perdu = (e: unknown) => { for (let x = e; x instanceof Error; x = x.cause) if (/NOT NULL constraint failed: audit_log\.action/.test(x.message)) return true; return false; };

export async function creerSelection(db: Db, actor: string, cityId: string, s: Saisie, now = new Date()) {
  const id = crypto.randomUUID().replaceAll('-', '');
  await db.batch([
    db.insert(selections).values({ id, cityId, ...s, status: 'draft', createdBy: actor, createdAt: now, updatedAt: now }),
    journal(db, actor, sql`1`, 'created', id, now, s),
  ]);
  return id;
}

/** Corrige une sélection sans toucher à ses dates. `lu` : son état quand la page a été ouverte ; quelqu'un d'autre l'a changée depuis, on ne l'écrase pas. */
export async function corrigerSelection(db: Db, actor: string, r: SelectionRow, s: Saisie, lu: number, now = new Date()) {
  if (etat(r, now) === 'over' || r.status === 'withdrawn') throw new SelectionError('Cette sélection est terminée. Duplique-la pour la reprendre.');
  const before = { theme: r.theme, title: r.title, intro: r.intro, pinned: r.pinned, excluded: r.excluded, featured: r.featured };
  await ecrire(db, () => [
    journal(db, actor, sql`EXISTS (SELECT 1 FROM selections WHERE id = ${r.id} AND updated_at = ${lu} AND status = ${r.status})`, 'edited', r.id, now, s, before),
    db.update(selections).set({ ...s, updatedAt: stamp(r, now) }).where(eq(selections.id, r.id)),
  ], async () => new SelectionError('La sélection a changé entre-temps. Rouvre-la avant de corriger.'));
}
/** Toujours plus récent que l'état lu, même à la même milliseconde. */
const stamp = (r: SelectionRow, now: Date) => new Date(Math.max(+now, +r.updatedAt + 1));

type Write = Parameters<Db['batch']>[0][number];
async function ecrire(db: Db, writes: () => [Write, ...Write[]], lost: () => Promise<SelectionError>) {
  try { await db.batch(writes()); } catch (e) { if (!perdu(e)) throw e; throw await lost(); }
}

type Creneau = { startsAt: Date; endsAt: Date | null };
/** Ce qui est ou sera à l'affiche dans la ville, sauf `id`, dans l'ordre. */
export const occupes = (db: Db, cityId: string, id: string | null) => db.select().from(selections)
  .where(and(eq(selections.cityId, cityId), eq(selections.status, 'published'), id ? ne(selections.id, id) : undefined)).orderBy(asc(selections.startsAt));
/** La sélection qui gêne et un créneau libre. `enCours` : la nôtre est déjà à l'affiche, son début ne bouge plus ; elle peut seulement finir plus tôt. */
export function conflitAvec(span: Creneau, busy: SelectionRow[], enCours = false): NonNullable<SelectionError['conflit']> | null {
  const o = busy.find((b) => chevauche(span, { startsAt: b.startsAt!, endsAt: b.endsAt }));
  return o ? { id: o.id, title: o.title, startsAt: o.startsAt!, endsAt: o.endsAt, propose: enCours ? (o.startsAt! > span.startsAt ? { startsAt: span.startsAt, endsAt: o.startsAt } : null) : creneauLibre(span, busy) } : null;
}
export const direConflit = (c: NonNullable<SelectionError['conflit']>, tz: string) => `« ${c.title} » occupe déjà ce créneau, du ${enClair(c.startsAt, tz)}${c.endsAt ? ` au ${enClair(c.endsAt, tz)}` : ', sans date de fin'}.`;

/** Met à l'affiche, tout de suite ou plus tard. Un créneau déjà pris dans la même ville est refusé par la base, jamais écrasé. */
export async function publierSelection(db: Db, actor: string, r: SelectionRow, span: Creneau, tz: string, now = new Date()) {
  if (r.status === 'withdrawn' || etat(r, now) === 'over') throw new SelectionError('Cette sélection est terminée. Duplique-la pour la reprendre.');
  if (span.endsAt && span.endsAt <= span.startsAt) throw new SelectionError('La fin doit venir après le début.');
  if (span.endsAt && span.endsAt <= now) throw new SelectionError('Ce créneau est déjà passé.');
  const { startsAt, endsAt } = span, end = endsAt ? +endsAt : null;
  const libre = sql`NOT EXISTS (SELECT 1 FROM selections o WHERE o.city_id = ${r.cityId} AND o.id <> ${r.id} AND o.status = 'published'
    AND (${end} IS NULL OR o.starts_at < ${end}) AND (o.ends_at IS NULL OR o.ends_at > ${+startsAt}))`;
  await ecrire(db, () => [
    journal(db, actor, sql`${libre} AND EXISTS (SELECT 1 FROM selections WHERE id = ${r.id} AND updated_at = ${+r.updatedAt} AND status = ${r.status})`, startsAt <= now ? 'published' : 'planned', r.id, now,
      { startsAt: startsAt.toISOString(), endsAt: endsAt?.toISOString() ?? null }, { status: r.status, startsAt: r.startsAt?.toISOString() ?? null, endsAt: r.endsAt?.toISOString() ?? null }),
    db.update(selections).set({ status: 'published', startsAt, endsAt, updatedAt: stamp(r, now) }).where(eq(selections.id, r.id)),
  ], async () => {
    const c = conflitAvec(span, await occupes(db, r.cityId, r.id), etat(r, now) === 'live' && +span.startsAt === +r.startsAt!);
    return c ? new SelectionError(direConflit(c, tz), c) : new SelectionError('La sélection a changé entre-temps. Rouvre-la avant de publier.');
  });
}
/** Le premier créneau de même durée après les occupés ; null si l'un d'eux n'a pas de fin. */
export function creneauLibre(span: { startsAt: Date; endsAt: Date | null }, busy: { startsAt: Date | null; endsAt: Date | null }[]) {
  let s: typeof span | null = span;
  for (let i = 0; s && i <= busy.length; i++) {
    const hit = busy.find((o) => o.startsAt && chevauche(s!, { startsAt: o.startsAt, endsAt: o.endsAt }));
    if (!hit) return s;
    s = decale(s, { startsAt: hit.startsAt!, endsAt: hit.endsAt });
  }
  return null;
}

/** Retire de l'affiche ou annule une programmation : l'Accueil revient aussitôt au choix automatique. */
export async function retirerSelection(db: Db, actor: string, r: SelectionRow, now = new Date()) {
  if (r.status !== 'published' || etat(r, now) === 'over') throw new SelectionError('Cette sélection n’est plus à l’affiche.');
  await ecrire(db, () => [
    journal(db, actor, sql`EXISTS (SELECT 1 FROM selections WHERE id = ${r.id} AND status = 'published')`, 'withdrawn', r.id, now, {}, { startsAt: r.startsAt?.toISOString() ?? null, endsAt: r.endsAt?.toISOString() ?? null }),
    db.update(selections).set({ status: 'withdrawn', updatedAt: stamp(r, now) }).where(eq(selections.id, r.id)),
  ], async () => new SelectionError('Cette sélection n’est plus à l’affiche.'));
}

/** Un brouillon identique, sans dates. */
export const dupliquerSelection = (db: Db, actor: string, r: SelectionRow, now = new Date()) =>
  creerSelection(db, actor, r.cityId, { theme: r.theme, title: r.title, intro: r.intro, pinned: r.pinned, excluded: r.excluded, featured: r.featured }, now);
