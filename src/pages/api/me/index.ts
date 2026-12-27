import type { APIRoute } from 'astro';
import { meView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → { signedIn, name, initial, image, woffees, profileUrl, manager, admin, counts } : l'écran Moi. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, meView);
