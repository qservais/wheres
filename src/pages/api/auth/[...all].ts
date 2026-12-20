import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getAuth } from '../../../auth/auth';

// En prod, src/worker.ts passe /api/auth/* directement à Better Auth. En dev, astro.config ajoute la barre
// finale exigée par Astro ; on la retire ici, Better Auth ne connaît que les chemins sans barre.
export const ALL: APIRoute = ({ request }) => {
  const url = new URL(request.url);
  url.pathname = url.pathname.replace(/\/+$/, '');
  return getAuth(env, request.url).handler(new Request(url, request));
};
