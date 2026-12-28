import type { APIRoute } from 'astro';
import { documentView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → mon document : couverture et feuillet d'identité du passeport. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, documentView);
