import { HttpError } from '../../src/auth/guards';
import { apiCtx } from './fixtures';

/** Cookies d'un appareil, comme AstroCookies : ce qui est posé se relit. */
export const cookieJar = (jar: Record<string, string> = {}) => ({ jar, get: (k: string) => (k in jar ? { value: jar[k] } : undefined), set: (k: string, v: string) => { jar[k] = v; }, has: (k: string) => k in jar, delete: (k: string) => { delete jar[k]; } });
export interface Call { user?: unknown; query?: string; params?: Record<string, string>; form?: Record<string, string | File | string[]>; down?: boolean; html?: boolean; cookies?: ReturnType<typeof cookieJar>; /** Âge de la session, en heures. */ age?: number }

/** Appelle une route comme l'app : `Accept: application/json`, formulaire si `form`. `down` : session illisible. Les refus des gardes sont rendus comme par le middleware. */
export async function callApp(route: unknown, o: Call = {}) {
  let body: FormData | undefined;
  if (o.form) { body = new FormData(); for (const [k, v] of Object.entries(o.form)) for (const x of Array.isArray(v) ? v : [v]) body.append(k, x); }
  const ctx = apiCtx(new Request(`https://wheres.coffee/api/x/${o.query ?? ''}`, { method: body ? 'POST' : 'GET', body, headers: o.html ? { accept: 'text/html' } : { accept: 'application/json' } }), o.user ?? null, o.params);
  Object.assign(ctx.locals, { authDown: !!o.down, sessionStart: new Date(Date.now() - (o.age ?? 0) * 36e5) });
  ctx.cookies = o.cookies ?? cookieJar();
  const res: Response = await (async () => { try { return await (route as (c: unknown) => Promise<Response>)(ctx); } catch (e) { if (e instanceof HttpError) return e.response; throw e; } })();
  const text = await res.text();
  let json: any = null; try { json = JSON.parse(text); } catch { /* réponse sans JSON */ }
  return { res, status: res.status, body: json, text, location: res.headers.get('location') };
}
