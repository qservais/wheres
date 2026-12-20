import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { activeOffers, myRedemptions } from '../../../domain/shop';
import { balance } from '../../../domain/woffees';

/** GET → { offers, balance, redemptions } (balance et redemptions null pour un anonyme). */
export const GET: APIRoute = async (ctx) => {
  const db = getDb(env);
  const u = ctx.locals.user;
  const [list, bal, mine] = await Promise.all([activeOffers(db), u ? balance(db, u.id) : null, u ? myRedemptions(db, u.id) : null]);
  return Response.json({ offers: list, balance: bal, redemptions: mine }, { headers: { 'cache-control': 'private, no-store' } });
};
