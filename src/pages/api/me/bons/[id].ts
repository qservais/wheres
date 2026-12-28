import type { APIRoute } from 'astro';
import { bonDetail } from '../../../../domain/me';
import { memberJson } from '../../../../lib/member-json';

/** GET → { signedIn, bon } : un seul bon du membre, avec son code s'il est encore à utiliser. Inconnu ou à quelqu'un d'autre : null, sans dire lequel. */
export const GET: APIRoute = ({ locals, params }) => memberJson(locals.user, (db, me) => bonDetail(db, me, params.id ?? ''));
