import { and, eq, isNull } from 'drizzle-orm';
import { env } from 'cloudflare:workers';
import { getDb } from '../db/client';
import { businessManagers } from '../db/schema';
import type { SessionUser } from './auth';

/** Réponse HTTP levée par un garde ; interceptée par src/middleware.ts. */
export class HttpError extends Error {
  constructor(public response: Response) {
    super(`HTTP ${response.status}`);
  }
}

interface GuardCtx { url: URL; locals: App.Locals }

const forbidden = () => new HttpError(new Response('Accès refusé', { status: 403, headers: { 'cache-control': 'private, no-store' } }));

export function loginUrl(url: URL): string {
  return `/fr/connexion/?next=${encodeURIComponent(url.pathname + url.search)}`;
}

/** Utilisateur connecté, sinon redirection vers la connexion (303, retour via `next`). */
export function requireUser(ctx: GuardCtx): SessionUser {
  const u = ctx.locals.user;
  if (!u) throw new HttpError(new Response(null, { status: 303, headers: { location: loginUrl(ctx.url), 'cache-control': 'no-store' } }));
  return u;
}

/** `admin` inclut `editor`. 403 sinon. */
export function requireRole(ctx: GuardCtx, role: 'editor' | 'admin'): SessionUser {
  const u = requireUser(ctx);
  if (u.role === 'admin' || u.role === role) return u;
  throw forbidden();
}

/** Gestionnaire actif (revoked_at IS NULL) du café, sinon 403. */
export async function requireCafeManager(ctx: GuardCtx, cafeId: string): Promise<SessionUser> {
  const u = requireUser(ctx);
  const row = await getDb(env).select({ c: businessManagers.cafeId }).from(businessManagers)
    .where(and(eq(businessManagers.cafeId, cafeId), eq(businessManagers.userId, u.id), isNull(businessManagers.revokedAt)))
    .get();
  if (!row) throw forbidden();
  return u;
}
