import type { APIRoute } from 'astro';
import { toVisitView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → { signedIn, toVisit, visited } : la page « À visiter ». */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, toVisitView);
