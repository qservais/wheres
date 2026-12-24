// Woffees : monnaie du passeport. Le solde est la somme d'un journal en ajout seul (woffee_ledger).
// Une visite est unique par (membre, café, jour) : la créditer une seule fois par id suffit pour « au plus une fois par jour ».
import { and, eq, ne, sum } from 'drizzle-orm';
import type { Db } from '../db/client';
import { visits, woffeeLedger } from '../db/schema';
import { ulid } from '../lib/id';

/** Montants réglables ici seulement. */
export const WOFFEE_RULES = {
  firstConfirmedVisit: 30, // première visite confirmée d'un café
  repeatConfirmedVisit: 10, // nouvelle visite confirmée du même café, un autre jour
  declaredVisit: 5, // visite déclarée ou souvenir, une fois par café (creditDeclared)
  badge: 50,
  firstReview: 15, // premier avis d'un membre sur un café
  crown: 20, // première Couronne des habitués d'un café (clé crown:<cafeId>), jamais reprise
  streak: 30, // palier de série (4, 8 et 12 semaines validées d'affilée), une fois par palier (clé streak:<n>)
  quest: 20, // quête de la semaine réussie, une fois par semaine (clé quest:<semaine ISO>)
} as const;

type Visit = typeof visits.$inferSelect;

export async function balance(db: Db, userId: string): Promise<number> {
  const r = await db.select({ n: sum(woffeeLedger.amount) }).from(woffeeLedger).where(eq(woffeeLedger.userId, userId)).get();
  return Number(r?.n ?? 0);
}

async function creditedFor(db: Db, userId: string, ref: string): Promise<number> {
  const r = await db.select({ n: sum(woffeeLedger.amount) }).from(woffeeLedger)
    .where(and(eq(woffeeLedger.userId, userId), eq(woffeeLedger.ref, ref))).get();
  return Number(r?.n ?? 0);
}

/** Inscrit une ligne ; idempotent sur (user, reason, ref). Renvoie le montant réellement crédité. */
export async function credit(db: Db, userId: string, amount: number, reason: string, ref: string): Promise<number> {
  const rows = await creditMany(db, userId, amount, reason, [ref]);
  return rows[0]?.amount ?? 0;
}

/** La même écriture pour plusieurs refs, sans l'exécuter seule : à joindre au batch de ce qu'elle paie. 16 refs au plus (100 paramètres par requête D1). */
export const creditMany = (db: Db, userId: string, amount: number, reason: string, refs: string[]) =>
  db.insert(woffeeLedger).values(refs.map((ref) => ({ id: ulid(), userId, amount, reason, ref, createdAt: new Date() })))
    .onConflictDoNothing().returning({ amount: woffeeLedger.amount });

/**
 * Crédite une déclaration (visite notée ou souvenir), seulement si ce café n'a encore rien rapporté au membre : sinon il suffirait
 * de noter le même café à d'autres dates. Une seule instruction SQL : des envois simultanés ne paient qu'une fois.
 */
export async function creditDeclared(db: Db, userId: string, cafeId: string, reason: 'visit' | 'retro', ref: string): Promise<number> {
  const row = await db.$client.prepare(`INSERT INTO woffee_ledger (id, user_id, amount, reason, ref, created_at)
    SELECT ?1, ?2, ?3, ?4, ?5, ?6
    WHERE (SELECT COALESCE(SUM(amount), 0) FROM woffee_ledger WHERE user_id = ?2
      AND (ref = 'retro:' || ?7 OR ref IN (SELECT id FROM visits WHERE user_id = ?2 AND cafe_id = ?7))) <= 0
    ON CONFLICT DO NOTHING RETURNING amount`)
    .bind(ulid(), userId, WOFFEE_RULES.declaredVisit, reason, ref, Date.now(), cafeId).first<{ amount: number }>();
  return row?.amount ?? 0;
}

/**
 * Crédite une visite qui vient d'être enregistrée ou fusionnée. Une visite déclarée devenue confirmée
 * le même jour reçoit la différence (ligne `visit_upgrade`). Renvoie les woffees gagnés par cet appel.
 */
export async function awardVisit(db: Db, userId: string, visit: Visit): Promise<number> {
  if (visit.confirmation !== 'confirmed') return creditDeclared(db, userId, visit.cafeId, 'visit', visit.id);
  const earlier = await db.select({ id: visits.id }).from(visits).where(and(
    eq(visits.userId, userId), eq(visits.cafeId, visit.cafeId), eq(visits.confirmation, 'confirmed'), ne(visits.id, visit.id),
  )).get();
  const target = earlier ? WOFFEE_RULES.repeatConfirmedVisit : WOFFEE_RULES.firstConfirmedVisit;
  const already = await creditedFor(db, userId, visit.id);
  if (target <= already) return 0;
  return credit(db, userId, target - already, already ? 'visit_upgrade' : 'visit', visit.id);
}

/** Écriture inverse de tout ce qu'une ref (visite, avis) a rapporté (à joindre au batch de suppression). */
export async function reversalFor(db: Db, userId: string, ref: string, reason = 'visit_reversal') {
  const earned = await creditedFor(db, userId, ref);
  return earned ? { id: ulid(), userId, amount: -earned, reason, ref, createdAt: new Date() } : null;
}

export function ledger(db: Db, userId: string) {
  return db.select({ amount: woffeeLedger.amount, reason: woffeeLedger.reason, ref: woffeeLedger.ref, createdAt: woffeeLedger.createdAt })
    .from(woffeeLedger).where(eq(woffeeLedger.userId, userId)).orderBy(woffeeLedger.createdAt);
}
