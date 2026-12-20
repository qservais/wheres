import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getAuth } from '../../../auth/auth';

export const ALL: APIRoute = ({ request }) => getAuth(env, request.url).handler(request);
