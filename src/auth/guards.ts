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

interface GuardCtx { url: URL; locals: App.Locals; request?: Request }

const forbidden = () => new HttpError(new Response('Accès refusé', { status: 403, headers: { 'cache-control': 'private, no-store' } }));

export function loginUrl(url: URL): string {
  return `/fr/connexion/?next=${encodeURIComponent(url.pathname + url.search)}`;
}

/**
 * Utilisateur connecté, sinon redirection vers la connexion (303, retour via `next`).
 * Sur /api/ : 401 pour un appel de script (un `fetch` suivrait le 303 et lirait la page de connexion comme un succès) ;
 * un formulaire HTML revient, après connexion, sur la page d'où il a été posté (l'URL de l'API ne répond pas en GET).
 */
export function requireUser(ctx: GuardCtx): SessionUser {
  const u = ctx.locals.user;
  if (u) return u;
  let from = ctx.url;
  if (from.pathname.startsWith('/api/')) {
    // Session illisible (panne) : on ne sait pas qui appelle. Un 401 voudrait dire « déconnecté » et l'app oublierait le membre.
    if (!ctx.request?.headers.get('accept')?.includes('text/html')) throw new HttpError(ctx.locals.authDown
      ? Response.json({ error: 'indisponible' }, { status: 503, headers: { 'retry-after': '30', 'cache-control': 'private, no-store' } })
      : new Response('Connexion requise', { status: 401, headers: { 'cache-control': 'private, no-store' } }));
    const ref = ctx.request.headers.get('referer') ?? '';
    from = URL.canParse(ref) && new URL(ref).origin === from.origin ? new URL(ref) : new URL('/fr/passport/', from);
  }
  throw new HttpError(new Response(null, { status: 303, headers: { location: loginUrl(from), 'cache-control': 'no-store' } }));
}

/** `admin` inclut `editor`. 403 sinon. */
export function requireRole(ctx: GuardCtx, role: 'editor' | 'admin'): SessionUser {
  const u = requireUser(ctx);
  if (u.role === 'admin' || u.role === role) return u;
  throw forbidden();
}

/** Espace de gestion : à appeler dans chaque page et chaque route. Le rôle est relu en base à chaque requête ; un autre membre voit une page introuvable. */
export function requireAdmin(ctx: GuardCtx): SessionUser {
  const u = requireUser(ctx);
  if (u.role === 'admin') return u;
  throw new HttpError(new Response(null, { status: 404, headers: { 'cache-control': 'private, no-store' } }));
}

/** Geste sensible : une session ouverte il y a plus de 24 h (téléphone prêté, cookie volé) ne suffit pas, on repasse par la connexion. */
export const recentLogin = (locals: App.Locals) => Date.now() - Number(locals.sessionStart) < 24 * 60 * 60 * 1000;
export const confirmUrl = (next: string) => `/fr/connexion/?next=${encodeURIComponent(next)}&erreur=confirmer`;

/** Gestionnaire actif (revoked_at IS NULL) du café, sinon 403. */
export async function requireCafeManager(ctx: GuardCtx, cafeId: string): Promise<SessionUser> {
  const u = requireUser(ctx);
  const row = await getDb(env).select({ c: businessManagers.cafeId }).from(businessManagers)
    .where(and(eq(businessManagers.cafeId, cafeId), eq(businessManagers.userId, u.id), isNull(businessManagers.revokedAt)))
    .get();
  if (!row) throw forbidden();
  return u;
}
