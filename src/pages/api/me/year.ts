import type { APIRoute } from 'astro';
import { yearView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → mon année en cafés, un écran par donnée présente. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, yearView);
