import type { APIRoute } from 'astro';
import { myCrownsView } from '../../../domain/member-page';
import { memberJson } from '../../../lib/member-json';

/** GET → { signedIn, listed, crowns } : mes couronnes du comptoir, même avec un profil privé. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, myCrownsView);
