import type { APIRoute } from 'astro';
import { friendsView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET → mes amis, les demandes en attente et le classement du mois entre nous. Les actions : POST /api/friends/. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, friendsView);
