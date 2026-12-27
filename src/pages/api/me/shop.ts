import type { APIRoute } from 'astro';
import { shopView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → la Boutique, lisible sans compte. Les bons viennent sans leur code. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, (db, me) => shopView(db, me), (db) => shopView(db, null));
