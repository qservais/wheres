import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { exportAccount } from '../../../domain/account';

// Astro.locals.user est posé par le middleware Better Auth (Task 6).
type Locals = { user?: { id: string } | null };

export const GET: APIRoute = async ({ locals }) => {
  const u = (locals as Locals).user;
  if (!u) return new Response(null, { status: 401 });
  const data = await exportAccount(getDb(env), u.id);
  if (!data) return new Response(null, { status: 404 });
  return new Response(JSON.stringify(data, null, 2), {
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-Disposition': 'attachment; filename="wheres-coffee-export.json"',
      'Cache-Control': 'private, no-store',
    },
  });
};
