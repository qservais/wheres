import type { APIRoute } from 'astro';
import { passportView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → l'écran Passeport : villes, passages récents, stickers obtenus, objectifs visibles, série, quête. N'attribue rien (`pending` dit qu'un sticker attend). */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, passportView);
