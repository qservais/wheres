import type { APIRoute } from 'astro';
import { settingsView } from '../../../domain/me';
import { maniesOff, presOff, readState } from '../../../lib/comme-dhab';
import { memberJson } from '../../../lib/member-json';

/** GET → mes réglages, ceux du compte et ceux de cet appareil (`device`). */
export const GET: APIRoute = ({ locals, cookies }) => memberJson(locals.user, (db, me) => {
  const dhab = readState(cookies, me.id);
  return settingsView(db, me, { dhab: !dhab.off, dhabSince: dhab.since || null, manies: !maniesOff(cookies, me.id), pres: !presOff(cookies, me.id) });
});
