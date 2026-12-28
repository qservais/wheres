import type { APIRoute } from 'astro';
import { ownerHome } from '../../../domain/owner';
import { memberJson } from '../../../lib/member-json';

/** « Mes cafés en gestion » et mes demandes. */
export const GET: APIRoute = ({ locals }) => memberJson(locals.user, ownerHome);
