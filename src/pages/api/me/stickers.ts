import type { APIRoute } from 'astro';
import { requireUser } from '../../../auth/guards';
import { claimStickers } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** POST sans corps → { signedIn, stickers, woffees } : attribue les stickers mérités en attente (`pending` du Passeport) et dit lesquels viennent d'arriver. Idempotent. 401 sans session. */
export const POST: APIRoute = async (ctx) => memberJson(requireUser(ctx), claimStickers);
