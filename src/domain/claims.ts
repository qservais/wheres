// Revendication des fiches et espace propriétaire.
// Règles : seule une décision humaine (decideClaim → verified) crée un droit ; une connexion (Google ou lien magique) n'en crée aucun.
// Nom et adresse passent par une edit_request modérée ; le reste s'applique directement, avec source 'owner'. Tout est journalisé.
import { and, eq, inArray, isNotNull, isNull, lt, max, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { businessClaims, businessManagers, cafeMedia, cafes, editRequests, fieldSources, openingExceptions, openingHours, PROOF_TYPE, user } from '../db/schema';
import { ulid } from '../lib/id';
import { stripGps } from '../lib/strip-gps';
import { logAudit } from './audit';
import { VISIBLE_STATUS } from './cafes';

export type Claim = typeof businessClaims.$inferSelect;
export type EditRequest = typeof editRequests.$inferSelect;
type ProofType = (typeof PROOF_TYPE)[number];
type Decision = 'verified' | 'refused' | 'disputed' | 'revoked';

export const CONTACT_EMAIL = 'contact@wheres.coffee';
export const PROOF_RETENTION_MS = 90 * 86_400_000;
export const SENSITIVE_FIELDS = ['name', 'address'] as const;
export const FACT_FIELDS = ['website', 'phone', 'instagram', 'facebook'] as const;

/** Erreur métier avec le statut HTTP à renvoyer. */
export class ClaimError extends Error {
  constructor(public status: 400 | 403 | 404 | 409 | 422, message: string) { super(message); }
}

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export interface ClaimInput { role: string; proEmail: string; proofType: ProofType; proofRef?: string | null }

export async function createClaim(db: Db, userId: string, cafeId: string, input: ClaimInput): Promise<Claim> {
  const role = input.role.trim().slice(0, 80);
  const proEmail = input.proEmail.trim().toLowerCase().slice(0, 254);
  if (!role) throw new ClaimError(422, 'Dis-nous ton rôle dans l’établissement.');
  if (!EMAIL.test(proEmail)) throw new ClaimError(422, 'Cette adresse professionnelle ne semble pas valide.');
  if (!PROOF_TYPE.includes(input.proofType)) throw new ClaimError(422, 'Choisis une preuve.');
  const cafe = await db.select({ id: cafes.id }).from(cafes).where(and(eq(cafes.id, cafeId), inArray(cafes.status, [...VISIBLE_STATUS]))).get();
  if (!cafe) throw new ClaimError(404, 'Café introuvable.');
  if (await isActiveManager(db, userId, cafeId)) throw new ClaimError(409, 'Tu gères déjà cette fiche.');
  if (await pendingClaim(db, userId, cafeId)) throw new ClaimError(409, 'Une demande est déjà en cours pour cette fiche.');

  const claim: Claim = {
    id: ulid(), cafeId, userId, role, proEmail, proofType: input.proofType, proofRef: input.proofRef?.trim().slice(0, 500) || null,
    challengeToken: input.proofType === 'domain_challenge' ? `wc-${crypto.randomUUID()}` : null,
    status: 'pending', reviewerId: null, reason: null, createdAt: new Date(), decidedAt: null,
  };
  await db.insert(businessClaims).values(claim);
  await logAudit(db, userId, 'claim.create', 'business_claim', claim.id, { cafeId, proofType: claim.proofType });
  return claim;
}

/** La demande en cours de ce membre sur cette fiche. */
export const pendingClaim = (db: Db, userId: string, cafeId: string) => db.select().from(businessClaims)
  .where(and(eq(businessClaims.userId, userId), eq(businessClaims.cafeId, cafeId), eq(businessClaims.status, 'pending'))).get();

/** Domaine officiel (sans www) tiré du site du café, ou null. */
export function officialDomain(website: string | null | undefined): string | null {
  if (!website) return null;
  try { return new URL(website.includes('://') ? website : `https://${website}`).hostname.replace(/^www\./, '') || null; } catch { return null; }
}

/** Le jeton est-il publié en TXT `_wheres-coffee.{domaine}` (DoH Cloudflare) ou dans `https://{domaine}/.well-known/wheres-coffee.txt` ? */
export async function checkDomainChallenge(claim: Pick<Claim, 'challengeToken'>, website: string | null, f: typeof fetch = fetch): Promise<boolean> {
  const domain = officialDomain(website);
  const token = claim.challengeToken;
  if (!domain || !token) return false;
  type Doh = { Answer?: { data: string }[] };
  const txt: Doh = await f(`https://cloudflare-dns.com/dns-query?name=_wheres-coffee.${domain}&type=TXT`, { headers: { accept: 'application/dns-json' } })
    .then((r) => (r.ok ? r.json() as Promise<Doh> : {}))
    .catch(() => ({}));
  if (txt.Answer?.some((a) => a.data.replace(/"/g, '').includes(token))) return true;
  const file = await f(`https://${domain}/.well-known/wheres-coffee.txt`, { redirect: 'manual' }).then((r) => (r.ok ? r.text() : '')).catch(() => '');
  return file.includes(token);
}

/** Décision humaine (scripts ops). verified crée le droit, revoked le retire immédiatement. */
export async function decideClaim(db: Db, reviewerId: string, claimId: string, status: Decision, reason?: string | null): Promise<Claim> {
  const claim = await db.select().from(businessClaims).where(eq(businessClaims.id, claimId)).get();
  if (!claim) throw new ClaimError(404, `Revendication introuvable : ${claimId}`);
  if (!['verified', 'refused', 'disputed', 'revoked'].includes(status)) throw new ClaimError(422, `Statut invalide : ${status}`);
  const why = reason?.trim() || null;
  if ((status === 'refused' || status === 'revoked') && !why) throw new ClaimError(422, `Une raison est obligatoire pour ${status}.`);
  const now = new Date();
  if (status === 'verified') {
    await db.insert(businessManagers).values({ cafeId: claim.cafeId, userId: claim.userId, grantedAt: now })
      .onConflictDoUpdate({ target: [businessManagers.cafeId, businessManagers.userId], set: { grantedAt: now, revokedAt: null } });
  } else {
    // Tout statut autre que verified retire un éventuel accès lié à cette personne sur ce café.
    await db.update(businessManagers).set({ revokedAt: now })
      .where(and(eq(businessManagers.cafeId, claim.cafeId), eq(businessManagers.userId, claim.userId), isNull(businessManagers.revokedAt)));
  }
  await db.update(businessClaims).set({ status, reason: why, reviewerId, decidedAt: now }).where(eq(businessClaims.id, claimId));
  await logAudit(db, reviewerId, `claim.${status}`, 'business_claim', claimId, { cafeId: claim.cafeId, userId: claim.userId, from: claim.status, reason: why });
  return { ...claim, status, reason: why, reviewerId, decidedAt: now };
}

export async function isActiveManager(db: Db, userId: string, cafeId: string): Promise<boolean> {
  return Boolean(await db.select({ c: businessManagers.cafeId }).from(businessManagers)
    .where(and(eq(businessManagers.cafeId, cafeId), eq(businessManagers.userId, userId), isNull(businessManagers.revokedAt))).get());
}

/** « Établissement revendiqué » : au moins un gestionnaire actif. */
export async function isClaimed(db: Db, cafeId: string): Promise<boolean> {
  return Boolean(await db.select({ c: businessManagers.userId }).from(businessManagers)
    .where(and(eq(businessManagers.cafeId, cafeId), isNull(businessManagers.revokedAt))).get());
}

/** La même question, posée dans la transaction d'écriture : vrai si la fiche est toujours tenue, ou toujours libre, comme à la préparation. */
export const heldStill = (cafeId: string, held: boolean) => sql`EXISTS (SELECT 1 FROM business_managers WHERE cafe_id = ${cafeId} AND revoked_at IS NULL) = ${held ? 1 : 0}`;

/** Justificatifs (R2 `claims/`) décidés depuis plus de 90 jours : objet supprimé, référence effacée. */
export async function purgeClaimProofs(db: Db, bucket: R2Bucket, now = new Date()): Promise<number> {
  const old = await db.select({ id: businessClaims.id, key: businessClaims.proofRef }).from(businessClaims)
    .where(and(eq(businessClaims.proofType, 'document'), isNotNull(businessClaims.proofRef), lt(businessClaims.decidedAt, new Date(now.getTime() - PROOF_RETENTION_MS))));
  for (const c of old) {
    if (c.key?.startsWith('claims/')) await bucket.delete(c.key);
    await db.update(businessClaims).set({ proofRef: null }).where(eq(businessClaims.id, c.id));
    await logAudit(db, null, 'claim.proof_purged', 'business_claim', c.id);
  }
  return old.length;
}

// ── Espace propriétaire ──────────────────────────────────────────────────────

/** Cafés gérés (champs de fiche uniquement : jamais de visites, favoris ni notes). */
export function managedCafes(db: Db, userId: string) {
  return db.select({ id: cafes.id, slug: cafes.slug, name: cafes.name, address: cafes.address, status: cafes.status })
    .from(businessManagers).innerJoin(cafes, eq(cafes.id, businessManagers.cafeId))
    .where(and(eq(businessManagers.userId, userId), isNull(businessManagers.revokedAt)));
}

export function claimsOf(db: Db, userId: string) {
  return db.select({ id: businessClaims.id, status: businessClaims.status, proofType: businessClaims.proofType, challengeToken: businessClaims.challengeToken, createdAt: businessClaims.createdAt, cafeId: cafes.id, cafeName: cafes.name, website: cafes.website })
    .from(businessClaims).innerJoin(cafes, eq(cafes.id, businessClaims.cafeId))
    .where(eq(businessClaims.userId, userId));
}

/** « Mes demandes » : ce qui attend, est contesté ou refusé, avec les mots de la page. */
export const CLAIM_LABEL = { pending: 'En cours de vérification', disputed: 'Contestée : on te contacte', refused: 'Refusée', verified: 'Vérifiée', revoked: 'Révoquée' } as const;
export const openClaims = <T extends { status: Claim['status'] }>(claims: T[]) => claims.filter((c) => c.status === 'pending' || c.status === 'disputed' || c.status === 'refused');

export const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
const DAY = /^\d{4}-\d{2}-\d{2}$/;

/** Créneaux d'une semaine ou d'un jour : heures valides, deux par jour au plus, sans chevauchement. */
export function checkSlots(hours: { weekday: number; opens: string; closes: string }[]): void {
  for (const h of hours) {
    if (!Number.isInteger(h.weekday) || h.weekday < 0 || h.weekday > 6 || !TIME.test(h.opens) || !TIME.test(h.closes) || h.opens === h.closes) {
      throw new ClaimError(422, 'Horaires invalides : une heure d’ouverture et de fermeture (HH:MM) par créneau.');
    }
  }
  for (const day of Map.groupBy(hours, (h) => h.weekday).values()) {
    const [a, b, extra] = day.sort((x, y) => x.opens.localeCompare(y.opens));
    // Seul le dernier créneau peut passer minuit (« 18:00 à 02:00 »).
    if (extra || (b && (a.closes < a.opens || a.closes > b.opens))) throw new ClaimError(422, 'Deux créneaux par jour au plus, sans chevauchement.');
  }
}

export interface OwnerPatch {
  name?: string; address?: string;
  website?: string; phone?: string; instagram?: string; facebook?: string;
  /** Remplace la semaine (deux créneaux au plus par jour, sans chevauchement ; jour absent = fermé). */
  hours?: { weekday: number; opens: string; closes: string }[];
  exception?: { date: string; closed: boolean; opens?: string | null; closes?: string | null; note?: string | null };
  photo?: { r2Key: string; credit: string };
  /** L'état que la personne avait sous les yeux (seenInfos ou seenHours). S'il n'est plus en ligne : 409, et rien n'est écrit. Absent : pas de contrôle. */
  seen?: string;
}
type Slot = { weekday: number; opens: string; closes: string };
export const seenInfos = (c: Pick<typeof cafes.$inferSelect, (typeof SENSITIVE_FIELDS)[number] | (typeof FACT_FIELDS)[number]>) => JSON.stringify([...SENSITIVE_FIELDS, ...FACT_FIELDS].map((f) => c[f]));
/** Même forme que `hoursNow`, lu dans la transaction. */
export const seenHours = (h: Slot[]) => h.map((x) => `${x.weekday} ${x.opens}-${x.closes}`).sort().join(',');
const hoursNow = (cafeId: string) => sql`(SELECT coalesce(group_concat(x), '') FROM (SELECT weekday || ' ' || opens || '-' || closes AS x FROM opening_hours WHERE cafe_id = ${cafeId} ORDER BY x))`;
const changed = () => new ClaimError(409, 'La fiche a changé depuis que tu l’as ouverte. Rien n’a été enregistré : relis-la, puis recommence.');

/**
 * Applique une modification du gestionnaire (dont les droits sont vérifiés par l'appelant ET ici).
 * Renvoie les edit_requests créées (pending pour nom, adresse et photo ; approved pour le reste).
 */
export async function submitOwnerEdit(db: Db, userId: string, cafeId: string, patch: OwnerPatch): Promise<EditRequest[]> {
  if (!(await isActiveManager(db, userId, cafeId))) throw new ClaimError(403, 'Accès refusé.');
  const cafe = await db.select().from(cafes).where(eq(cafes.id, cafeId)).get();
  if (!cafe) throw new ClaimError(404, 'Café introuvable.');
  const now = new Date();
  const out: EditRequest[] = [];
  const request = async (field: string, oldValue: string | null, newValue: string | null, sensitive: boolean) => {
    const row: EditRequest = { id: ulid(), cafeId, userId, field, oldValue, newValue, sensitive, status: sensitive ? 'pending' : 'approved', createdAt: now, decidedBy: sensitive ? null : userId };
    await db.insert(editRequests).values(row);
    await logAudit(db, userId, sensitive ? 'owner.edit_requested' : 'owner.edit_applied', 'cafe', cafeId, { field, oldValue, newValue, editRequestId: row.id });
    out.push(row);
  };
  const ownerSource = (field: string) => db.insert(fieldSources).values({ cafeId, field, sourceUrl: `https://wheres.coffee/fr/proprietaire/${cafeId}/`, sourceType: 'owner', verifiedAt: now })
    .onConflictDoUpdate({ target: [fieldSources.cafeId, fieldSources.field, fieldSources.sourceUrl], set: { verifiedAt: now } });

  const guarded = patch.seen !== undefined && !patch.hours;
  if (guarded && patch.seen !== seenInfos(cafe)) throw changed();
  for (const f of SENSITIVE_FIELDS) if (patch[f]?.trim() === '') throw new ClaimError(422, f === 'name' ? 'Le nom ne peut pas être vide.' : 'L’adresse ne peut pas être vide.');

  const facts: Partial<Record<(typeof FACT_FIELDS)[number], string | null>> = {};
  for (const f of FACT_FIELDS) {
    const raw = patch[f];
    if (raw === undefined) continue;
    const v = raw.trim().slice(0, 300) || null;
    if (v === cafe[f]) continue;
    if (v && (f === 'website' || f === 'facebook' || f === 'instagram') &&!/^https:\/\/[^\s]+\.[^\s]+$/.test(v)) throw new ClaimError(422, 'Les liens doivent commencer par https://');
    if (v && f === 'phone' && !/^\+?[\d\s./()-]{6,25}$/.test(v)) throw new ClaimError(422, 'Ce numéro de téléphone ne semble pas valide.');
    facts[f] = v;
  }
  if (Object.keys(facts).length) {
    const same = guarded ? [...SENSITIVE_FIELDS, ...FACT_FIELDS].map((f) => sql`${cafes[f]} IS ${cafe[f]}`) : []; // lu juste avant : une écriture entre les deux ne s'écrase pas
    const done = await db.update(cafes).set({ ...facts, updatedAt: now }).where(and(eq(cafes.id, cafeId), ...same)).returning({ id: cafes.id });
    if (!done.length) throw changed();
    for (const [f, v] of Object.entries(facts)) { await request(f, cafe[f as keyof typeof facts], v, false); await ownerSource(f); }
  }

  for (const f of SENSITIVE_FIELDS) {
    const v = patch[f]?.trim().slice(0, 200);
    if (v === undefined || v === cafe[f]) continue;
    const dup = await db.select({ id: editRequests.id }).from(editRequests).where(and(eq(editRequests.cafeId, cafeId), eq(editRequests.field, f), eq(editRequests.status, 'pending'))).get();
    if (dup) await db.update(editRequests).set({ status: 'refused', decidedBy: userId }).where(eq(editRequests.id, dup.id)); // remplacée par la nouvelle
    await request(f, cafe[f], v, true);
  }

  if (patch.hours) {
    checkSlots(patch.hours);
    const before = await db.select({ weekday: openingHours.weekday, opens: openingHours.opens, closes: openingHours.closes }).from(openingHours).where(eq(openingHours.cafeId, cafeId));
    // Le contrôle est dans la transaction : une semaine changée entre-temps fait insérer un jour impossible, la contrainte refuse et tout s'annule.
    const guard = patch.seen === undefined ? [] : [db.insert(openingHours).select(sql`SELECT ${cafeId}, -1, '', '', 'owner', 0 WHERE ${hoursNow(cafeId)} IS NOT ${patch.seen}`)];
    await db.batch([
      ...guard,
      db.delete(openingHours).where(eq(openingHours.cafeId, cafeId)),
      ...patch.hours.map((h) => db.insert(openingHours).values({ cafeId, ...h, source: 'owner', verifiedAt: now })),
    ] as unknown as Parameters<Db['batch']>[0]).catch((e) => { throw /opening_hours_weekday/.test(`${e} ${e?.cause}`) ? changed() : e; });
    await ownerSource('horaires');
    await request('hours', JSON.stringify(before), JSON.stringify(patch.hours), false);
  }

  if (patch.exception) {
    const e = patch.exception;
    if (!DAY.test(e.date) || Number.isNaN(Date.parse(e.date))) throw new ClaimError(422, 'Date invalide.');
    if (!e.closed && !(e.opens && e.closes && TIME.test(e.opens) && TIME.test(e.closes))) throw new ClaimError(422, 'Mets des horaires (HH:MM) ou coche « Fermé ».');
    const row = { id: ulid(), cafeId, date: e.date, closed: e.closed, opens: e.closed ? null : e.opens!, closes: e.closed ? null : e.closes!, note: e.note?.trim().slice(0, 140) || null, source: 'owner', createdBy: userId, status: 'approved' as const };
    // La dernière annonce remplace celle du même jour : sinon « fermé » saisi par erreur l'emporterait toujours.
    await db.batch([
      db.delete(openingExceptions).where(and(eq(openingExceptions.cafeId, cafeId), eq(openingExceptions.date, e.date))),
      db.insert(openingExceptions).values(row),
    ]);
    await request('exception', null, JSON.stringify(row), false);
  }

  if (patch.photo) {
    if (!patch.photo.r2Key.startsWith(`owner/${cafeId}/`)) throw new ClaimError(422, 'Photo invalide.');
    await request('photo', null, JSON.stringify({ r2Key: patch.photo.r2Key, credit: patch.photo.credit.trim().slice(0, 120) || cafe.name, rightsAttested: true }), true);
  }
  return out;
}

/** Stocke une photo propriétaire (non publiée) sous owner/{cafeId}/{ulid}. */
export async function storeOwnerPhoto(bucket: R2Bucket, cafeId: string, file: File, contentType: string): Promise<string> {
  const key = `owner/${cafeId}/${ulid()}`;
  await bucket.put(key, stripGps(await file.arrayBuffer()), { httpMetadata: { contentType } });
  return key;
}

/** Stocke un justificatif (privé, purgé 90 j après décision) sous claims/{userId}/{ulid}. */
export async function storeClaimProof(bucket: R2Bucket, userId: string, file: File, contentType: string): Promise<string> {
  const key = `claims/${userId}/${ulid()}`;
  await bucket.put(key, await file.arrayBuffer(), { httpMetadata: { contentType } });
  return key;
}

/** Modération (scripts ops) d'une edit_request en attente. Une photo approuvée passe en cafe_media `active`. */
export async function decideEdit(db: Db, bucket: R2Bucket, reviewerId: string, editId: string, status: 'approved' | 'refused', reason?: string | null): Promise<EditRequest> {
  const req = await db.select().from(editRequests).where(eq(editRequests.id, editId)).get();
  if (!req) throw new ClaimError(404, `Demande introuvable : ${editId}`);
  if (req.status !== 'pending') throw new ClaimError(409, `Demande déjà traitée (${req.status}).`);
  if (status !== 'approved' && status !== 'refused') throw new ClaimError(422, `Statut invalide : ${status}`);
  if (status === 'refused' && !reason?.trim()) throw new ClaimError(422, 'Une raison est obligatoire pour refuser.');
  const photo = req.field === 'photo' ? JSON.parse(req.newValue ?? '{}') as { r2Key: string; credit: string } : null;
  if (status === 'approved') {
    if (req.field === 'name' || req.field === 'address') {
      await db.update(cafes).set({ [req.field]: req.newValue!, updatedAt: new Date() }).where(eq(cafes.id, req.cafeId));
    } else if (photo) {
      const obj = await bucket.get(photo.r2Key);
      if (!obj) throw new ClaimError(404, 'Photo absente de R2.');
      const [cafe, pos] = await Promise.all([
        db.select({ website: cafes.website }).from(cafes).where(eq(cafes.id, req.cafeId)).get(),
        db.select({ p: max(cafeMedia.position) }).from(cafeMedia).where(eq(cafeMedia.cafeId, req.cafeId)).get(),
      ]);
      // `.webp` : seul suffixe servi par /media/ ; le vrai type (JPEG, PNG, WebP) reste dans les métadonnées R2.
      const key = `cafes/${req.cafeId}/owner-${ulid()}.webp`;
      await bucket.put(key, await obj.arrayBuffer(), { httpMetadata: obj.httpMetadata });
      await bucket.delete(photo.r2Key);
      await db.insert(cafeMedia).values({ id: ulid(), cafeId: req.cafeId, r2Key: key, sourceUrl: cafe?.website ?? 'https://wheres.coffee/', author: photo.credit, platform: 'owner', retrievedAt: new Date(), position: (pos?.p ?? -1) + 1 });
    } else {
      throw new ClaimError(422, `Champ non modérable : ${req.field}`);
    }
  } else if (photo) {
    await bucket.delete(photo.r2Key);
  }
  await db.update(editRequests).set({ status, decidedBy: reviewerId }).where(eq(editRequests.id, editId));
  await logAudit(db, reviewerId, `edit.${status}`, 'edit_request', editId, { cafeId: req.cafeId, field: req.field, reason: reason?.trim() || null });
  return { ...req, status, decidedBy: reviewerId };
}

/** Listes pour les scripts ops. */
export function listClaims(db: Db, status: Claim['status'] = 'pending') {
  return db.select({ id: businessClaims.id, status: businessClaims.status, cafe: cafes.slug, website: cafes.website, user: user.email, role: businessClaims.role, proEmail: businessClaims.proEmail, proofType: businessClaims.proofType, proofRef: businessClaims.proofRef, challengeToken: businessClaims.challengeToken, createdAt: businessClaims.createdAt })
    .from(businessClaims).innerJoin(cafes, eq(cafes.id, businessClaims.cafeId)).innerJoin(user, eq(user.id, businessClaims.userId))
    .where(eq(businessClaims.status, status));
}

export function listEdits(db: Db, status: EditRequest['status'] = 'pending') {
  return db.select({ id: editRequests.id, cafe: cafes.slug, field: editRequests.field, oldValue: editRequests.oldValue, newValue: editRequests.newValue, user: user.email, createdAt: editRequests.createdAt })
    .from(editRequests).innerJoin(cafes, eq(cafes.id, editRequests.cafeId)).leftJoin(user, eq(user.id, editRequests.userId))
    .where(eq(editRequests.status, status));
}

/** Notification interne (à contact@) : revendication, modification d'un gérant, proposition d'un Éclaireur. */
export function opsMail(subject: string, lines: string[], how = 'À traiter via les scripts ops (list-claims / list-edits).') {
  const text = `${lines.join('\n')}\n\n${how}`;
  const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
  return { to: CONTACT_EMAIL, subject: `[Where's Coffee?] ${subject}`, text, html: `<pre style="font:14px/1.5 ui-monospace,monospace">${esc(text).replace(/https:\/\/[^\s<]+/g, '<a href="$&">$&</a>')}</pre>` };
}
