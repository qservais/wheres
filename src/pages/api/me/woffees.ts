import type { APIRoute } from 'astro';
import { releveView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → mon relevé de woffees, du plus récent au plus ancien. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, releveView);
