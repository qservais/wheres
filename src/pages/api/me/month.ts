import type { APIRoute } from 'astro';
import { monthView } from '../../../domain/me';
import { clock, maniesOff } from '../../../lib/comme-dhab';
import { memberJson } from '../../../lib/member-json';

/** GET ?m=AAAA-MM → mes petites manies d'un mois, ou `off` si elles sont coupées sur cet appareil. */
export const GET: APIRoute = ({ locals, url, cookies }) => memberJson(locals.user, (db, me) =>
  monthView(db, me, { asked: url.searchParams.get('m'), off: maniesOff(cookies, me.id), now: clock(cookies) }));
