import type { APIRoute } from 'astro';
import { contributionsView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → mes contributions et ce que la rédaction en a dit. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, contributionsView);
