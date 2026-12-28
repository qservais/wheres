import type { APIRoute } from 'astro';
import { requireUser } from '../../../auth/guards';
import { claimStickers } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';
import { rateLimiter, tooMany } from '../../../lib/voter';

const limited = rateLimiter(20);

/** POST sans corps → { signedIn, stickers, woffees } : attribue les stickers mérités en attente (`pending` du Passeport) et dit lesquels viennent d'arriver. Idempotent. 401 sans session, 429 au-delà de 20 demandes par minute. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  return limited(user.id) ? tooMany() : memberJson(user, claimStickers);
};
