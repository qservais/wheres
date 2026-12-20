import type { Db } from '../db/client';
import { auditLog } from '../db/schema';

/** Acteur des mutations faites par les scripts scripts/ops/. */
export const OPS_ACTOR = 'claude-ops';

export async function logAudit(db: Db, actorId: string | null, action: string, entity: string, entityId: string | null, payload?: unknown): Promise<void> {
  await db.insert(auditLog).values({ id: crypto.randomUUID(), actorId, action, entity, entityId, payload: payload ?? null, createdAt: new Date() });
}
