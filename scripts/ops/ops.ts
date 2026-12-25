// Logique des scripts ops (testée en intégration). Chaque mutation écrit audit_log avec actor_id = 'claude-ops'.
import { and, eq, or, sql } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { businessClaims, cafeGroupMembers, cafeGroups, cafeMedia, cafes, CAFE_STATUS, cities, editRequests, OFFER_STATUS, offers, placeLinks, reviews, user, USER_ROLE, visits } from '../../src/db/schema';
import { ulid } from '../../src/lib/id';
import { deleteAccount } from '../../src/domain/account';
import { logAudit, OPS_ACTOR } from '../../src/domain/audit';
import { findDuplicates, normalizeName, OpsError, resolveCafe } from '../../src/domain/cafe-ops';
import { isActiveManager, isClaimed, managedCafes } from '../../src/domain/claims';
import { execute, simulate, type Args } from '../../src/domain/ops/engine';
import { OPERATIONS } from '../../src/domain/ops/operations';
import { cafeStatut } from '../../src/domain/ops/cafes';
import type { PlaceCandidate, PlaceProvider } from '../../src/providers/place-provider';

export { findDuplicates, normalizeName, OpsError, resolveCafe };

type CafeStatus = (typeof CAFE_STATUS)[number];
type Role = (typeof USER_ROLE)[number];
type Cafe = typeof cafes.$inferSelect;

/** Commandes de scripts/ops qui n'écrivent qu'après `wc.ts confirmer` (tests/unit/ops-commands.test.ts vérifie la liste). */
export const A_CONFIRMER = ['contributions', 'create-offer', 'decide-claim', 'decide-edit', 'decide-report', 'exclude-member', 'media-variants', 'scc-backfill', 'set-role', 'update-offer'] as const;

/** Raccourci de simulation : la même chose que `wc cafe statut`, avec la ligne à lancer après le oui. */
export async function statusPlan(db: Db, cafe: string, statut: CafeStatus, target: string) {
  const out = await simulate(db, cafeStatut, { cafe, statut }, target);
  return out.code ? { ...out, confirmer: `npx tsx scripts/wc.ts confirmer ${out.code} cafe statut --cafe ${cafe} --statut ${statut} --env ${target}` } : out;
}

// ── Ce que Quentin voit avant de confirmer : l'état actuel. S'il change, le code ne vaut plus. ──

const found = <T>(row: T | undefined, what: string): T => { if (!row) throw new OpsError(`Introuvable : ${what}`); return row; };
/** Une enseigne et toutes ses adresses : son nom vaut pour chacune. */
async function groupState(db: Db, id: string) {
  const g = await db.select({ nom: cafeGroups.name }).from(cafeGroups).where(eq(cafeGroups.id, id)).get();
  const adresses = await db.select({ slug: cafes.slug }).from(cafeGroupMembers).innerJoin(cafes, eq(cafes.id, cafeGroupMembers.cafeId)).where(eq(cafeGroupMembers.groupId, id)).orderBy(cafes.slug);
  return g ? { id, nom: g.nom, adresses: adresses.map((a) => a.slug) } : null;
}
export const cafeStates = (db: Db, refs: string[]) => Promise.all(refs.map(async (ref) => {
  const c = await resolveCafe(db, ref);
  const [tenu, groupe, lien, offres] = await Promise.all([
    isClaimed(db, c.id), db.select({ id: cafeGroupMembers.groupId }).from(cafeGroupMembers).where(eq(cafeGroupMembers.cafeId, c.id)).get(),
    db.select({ id: placeLinks.placeId, statut: placeLinks.matchStatus, verifieLe: placeLinks.checkedAt }).from(placeLinks).where(eq(placeLinks.cafeId, c.id)).get(), db.select({ id: offers.id, titre: offers.title, statut: offers.status }).from(offers).where(eq(offers.cafeId, c.id)).orderBy(offers.id),
  ]);
  return {
    cafe: c.name, slug: c.slug, statut: c.status, quartier: c.quartier, tenuParSonGerant: tenu, institution: c.institutionReason, institutionLe: c.institutionAt, chouchouRetireLe: c.popularSuppressedAt,
    enseigne: groupe ? await groupState(db, groupe.id) : null, lienGoogle: lien ?? null, offres,
  };
}));
export async function offerState(db: Db, id: string) {
  const o = found((await listOffers(db)).find((x) => x.id === id), `offre ${id}`);
  return { ...o, tenuParSonGerant: await isClaimed(db, o.cafeId) };
}
/** Ni nom ni e-mail : seulement de quoi reconnaître la portée du geste. `gere` : les fiches qui perdraient leur gérant avec ce compte. */
export async function memberState(db: Db, ref: string) {
  const u = found(await db.select({ id: user.id, role: user.role }).from(user).where(or(eq(user.id, ref), eq(user.email, ref.trim().toLowerCase()))).get(), 'ce compte');
  return { membre: u.id, role: u.role, avis: await db.$count(reviews, eq(reviews.userId, u.id)), visites: await db.$count(visits, eq(visits.userId, u.id)), gere: (await managedCafes(db, u.id)).map((c) => c.slug).sort() };
}
export async function claimState(db: Db, id: string) {
  const { cafeId, ...c } = found(await db.select({ cafeId: businessClaims.cafeId, cafe: cafes.slug, site: cafes.website, membre: businessClaims.userId, role: businessClaims.role, preuve: businessClaims.proofType, statut: businessClaims.status, raison: businessClaims.reason, decideeLe: businessClaims.decidedAt }).from(businessClaims).innerJoin(cafes, eq(cafes.id, businessClaims.cafeId)).where(eq(businessClaims.id, id)).get(), `revendication ${id}`);
  return { ...c, tenuParSonGerant: await isClaimed(db, cafeId), accesDeCeMembre: await isActiveManager(db, c.membre, cafeId) };
}
/** `maintenant` est relu sur la fiche : `alaDemande` date du jour où le gérant a écrit, la fiche a pu changer depuis. */
export async function editState(db: Db, id: string) {
  const e = found(await db.select().from(editRequests).where(eq(editRequests.id, id)).get(), `demande ${id}`), c = await resolveCafe(db, e.cafeId);
  const maintenant = e.field === 'name' || e.field === 'address' ? c[e.field]
    : e.field === 'photo' ? await db.select({ photo: cafeMedia.r2Key, position: cafeMedia.position }).from(cafeMedia).where(and(eq(cafeMedia.cafeId, c.id), eq(cafeMedia.status, 'active'))).orderBy(cafeMedia.position, cafeMedia.id) : null;
  return { cafe: c.slug, champ: e.field, maintenant, alaDemande: e.oldValue, propose: e.newValue, statut: e.status, tenuParSonGerant: await isClaimed(db, c.id) };
}
export const reviewState = async (db: Db, id: string) => found(await db.select({ cafe: cafes.slug, avis: reviews.body, statut: reviews.status }).from(reviews).innerJoin(cafes, eq(cafes.id, reviews.cafeId)).where(eq(reviews.id, id)).get(), `avis ${id}`);

/** Pour préparer une base d'essai : pas de confirmation. Aucune commande ne s'en sert. */
export function appliquer(db: Db, name: string, args: Args) {
  const op = OPERATIONS.find((o) => o.name === name);
  if (!op) throw new Error(`Opération inconnue : ${name}`);
  return execute(db, op, args, { channel: 'mac', confirmed: true });
}
export async function setCafeStatus(db: Db, ref: string, status: CafeStatus): Promise<Cafe> {
  await appliquer(db, 'cafe statut', { cafe: ref, statut: status });
  return resolveCafe(db, ref);
}

export async function publishCafe(db: Db, ref: string, { force = false } = {}): Promise<Cafe> {
  return setCafeStatus(db, (await publishable(db, ref, force)).id, 'published');
}
export async function publishable(db: Db, ref: string, force: boolean): Promise<Cafe> {
  const cafe = await resolveCafe(db, ref);
  const dups = await findDuplicates(db, cafe);
  if (dups.length && !force) throw new OpsError(`Doublon probable : ${dups.map((d) => `${d.slug} (${d.id})`).join(', ')}. Relancer avec --force si c'est voulu.`);
  return cafe;
}

/** Candidats Google pour un café. N'écrit rien (hors compteur api_usage du provider). */
export async function matchPlace(db: Db, provider: PlaceProvider, ref: string): Promise<{ cafe: Cafe; candidates: PlaceCandidate[] }> {
  const cafe = await resolveCafe(db, ref);
  const [city] = await db.select({ name: cities.nameFr }).from(cities).where(eq(cities.id, cafe.cityId));
  const candidates = await provider.searchCandidates({ name: cafe.name, address: cafe.address, city: city?.name ?? '' });
  return { cafe, candidates };
}

export async function setRole(db: Db, email: string, role: Role): Promise<void> {
  if (!USER_ROLE.includes(role)) throw new OpsError(`Rôle invalide : ${role} (${USER_ROLE.join(', ')})`);
  const [u] = await db.select({ id: user.id, role: user.role }).from(user).where(eq(user.email, email.trim().toLowerCase()));
  if (!u) throw new OpsError(`Aucun compte pour ${email}`);
  await db.update(user).set({ role, updatedAt: new Date() }).where(eq(user.id, u.id));
  await logAudit(db, OPS_ACTOR, 'user.set_role', 'user', u.id, { from: u.role, to: role });
}

/**
 * Exclusion d'un compte abusif (e-mail ou id) : ses avis sont retirés avec le compte (cascade de deleteAccount), comme le reste de ses données.
 * Raison interne obligatoire, journalisée sans l'adresse e-mail.
 */
export async function excludeMember(db: Db, bucket: R2Bucket, ref: string, reason: string) {
  if (!reason.trim()) throw new OpsError('--reason est requis');
  const [u] = await db.select({ id: user.id, role: user.role }).from(user).where(or(eq(user.id, ref), eq(user.email, ref.trim().toLowerCase())));
  if (!u) throw new OpsError(`Aucun compte pour ${ref}`);
  if (u.role !== 'user') throw new OpsError(`Compte ${u.role} : retire d'abord son rôle (set-role)`);
  const removed = await db.select({ id: reviews.id }).from(reviews).where(eq(reviews.userId, u.id));
  // shortcut: rien n'empêche la même adresse de se réinscrire (il faudrait une table d'adresses exclues, hachées, consultée à l'inscription dans src/auth) ; à ajouter au premier récidiviste.
  await deleteAccount(db, bucket, u.id);
  await logAudit(db, OPS_ACTOR, 'user.exclude', 'user', u.id, { reason: reason.trim(), reviews: removed.length });
  return { id: u.id, reviews: removed.length };
}

// ── Boutique ─────────────────────────────────────────────────────────────────

export interface OfferInput { cafe: string; title: string; description?: string; cost: string; stock: string; starts?: string; ends?: string; status?: string }

const intArg = (v: string, name: string, min: number) => {
  const n = Number(v);
  if (!Number.isInteger(n) || n < min) throw new OpsError(`--${name} doit être un entier ≥ ${min}`);
  return n;
};
const dateArg = (v: string | undefined, name: string) => {
  if (!v) return null;
  const d = new Date(v);
  if (Number.isNaN(d.getTime())) throw new OpsError(`--${name} : date invalide (ISO, ex. 2027-01-15)`);
  return d;
};

export async function createOffer(db: Db, input: OfferInput) {
  const cafe = await resolveCafe(db, input.cafe);
  const status = (input.status ?? 'active') as (typeof OFFER_STATUS)[number];
  if (!OFFER_STATUS.includes(status)) throw new OpsError(`Statut invalide : ${status} (${OFFER_STATUS.join(', ')})`);
  if (!input.title.trim()) throw new OpsError('--title est requis');
  const [startsAt, endsAt] = [dateArg(input.starts, 'starts'), dateArg(input.ends, 'ends')];
  if (startsAt && endsAt && endsAt <= startsAt) throw new OpsError('--ends doit suivre --starts');
  const [offer] = await db.insert(offers).values({
    id: ulid(), cafeId: cafe.id, title: input.title.trim(), description: input.description?.trim() || null,
    cost: intArg(input.cost, 'cost', 1), stock: intArg(input.stock, 'stock', 0), startsAt, endsAt, status,
  }).returning();
  await logAudit(db, OPS_ACTOR, 'offer.create', 'offer', offer.id, { cafeId: cafe.id, cost: offer.cost, stock: offer.stock });
  return offer;
}

/** Corrige le texte d'une offre, ou l'arrête (`archived` : les bons déjà échangés restent valables) ; ni prix, ni stock, ni dates : ils engagent ces bons. */
export async function updateOffer(db: Db, id: string, change: { title?: string; description?: string; status?: string }) {
  const status = change.status as (typeof OFFER_STATUS)[number] | undefined;
  if (status && !OFFER_STATUS.includes(status)) throw new OpsError(`Statut invalide : ${status} (${OFFER_STATUS.join(', ')})`);
  const [from] = await db.select({ title: offers.title, description: offers.description, status: offers.status }).from(offers).where(eq(offers.id, id));
  if (!from) throw new OpsError(`Offre introuvable : ${id}`);
  const to = { title: change.title?.trim() || from.title, description: change.description?.trim() || from.description, status: status ?? from.status };
  await db.update(offers).set(to).where(eq(offers.id, id));
  await logAudit(db, OPS_ACTOR, 'offer.update', 'offer', id, { from, to });
  return { id, ...to };
}

/** Toutes les offres (ou d'un statut), avec le nombre d'échanges et de codes utilisés. */
export function listOffers(db: Db, status?: string) {
  return db.select({
    id: offers.id, cafeId: offers.cafeId, cafe: cafes.name, title: offers.title, description: offers.description, cost: offers.cost, stock: offers.stock,
    startsAt: offers.startsAt, endsAt: offers.endsAt, status: offers.status,
    redeemed: sql<number>`(SELECT COUNT(*) FROM redemptions r WHERE r.offer_id = ${offers.id})`,
    used: sql<number>`(SELECT COUNT(*) FROM redemptions r WHERE r.offer_id = ${offers.id} AND r.used_at IS NOT NULL)`,
  }).from(offers).innerJoin(cafes, eq(cafes.id, offers.cafeId))
    .where(status ? eq(offers.status, status as (typeof OFFER_STATUS)[number]) : undefined);
}
