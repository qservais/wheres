import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it, vi } from 'vitest';
import { callAuth, getAuth, MAIL_MAX, safeNext } from '../../src/auth/auth';
import { HttpError, requireCafeManager, requireRole, requireUser } from '../../src/auth/guards';
import { getDb } from '../../src/db/client';
import { accountTag } from '../../src/lib/once';
import { onRequest } from '../../src/middleware';
import { GET as favorites } from '../../src/pages/api/favorites';
import { GET as me } from '../../src/pages/api/me/index';
import { GET as reviews } from '../../src/pages/api/reviews';
import { GET as visits } from '../../src/pages/api/visits';
import * as s from '../../src/db/schema';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

const ORIGIN = 'http://localhost:4321';
const ctx = (path: string, user: unknown) => ({ url: new URL(ORIGIN + path), locals: { user } as App.Locals });
const thrown = (fn: () => unknown): Response => {
  try { fn(); } catch (e) { if (e instanceof HttpError) return e.response; throw e; }
  throw new Error('aucune réponse levée');
};

beforeAll(async () => { await applyD1Migrations(env.DB, env.TEST_MIGRATIONS); });

const sent = new Map<string, string>(); // e-mail → URL du lien (sendMail écrit en console en dev)
const mailLog = vi.spyOn(console, 'info').mockImplementation((msg: string) => {
  const m = /\[mail:dev\] à (\S+)[\s\S]*?(http\S+magic-link\/verify\S+)/.exec(String(msg));
  if (m) sent.set(m[1], m[2]);
});
async function requestLink(email: string, ip: string, extra: object = {}) {
  const req = new Request(`${ORIGIN}/fr/connexion/`, { headers: { 'cf-connecting-ip': ip } });
  return callAuth(env, req, '/sign-in/magic-link', { email, callbackURL: '/fr/passport/', errorCallbackURL: '/fr/connexion/?erreur=lien', ...extra });
}
const lastToken = async (email: string) => new URL(sent.get(email)!).searchParams.get('token')!;
// Sans IP, toutes les vérifications partagent un seul compteur (5/min) : les tests de session passent la leur.
const verify = (token: string, ip?: string) => getAuth(env, ORIGIN).handler(new Request(
  `${ORIGIN}/api/auth/magic-link/verify?token=${token}&callbackURL=%2Ffr%2Fpassport%2F&errorCallbackURL=%2Ffr%2Fconnexion%2F%3Ferreur%3Dlien`,
  { headers: ip ? { 'cf-connecting-ip': ip } : {} },
));

describe('gardes', () => {
  it('sans session, /fr/passport/ redirige vers la connexion avec next', () => {
    const res = thrown(() => requireUser(ctx('/fr/passport/', null)));
    expect(res.status).toBe(303);
    expect(res.headers.get('location')).toBe('/fr/connexion/?next=%2Ffr%2Fpassport%2F');
  });

  it('API gardée : 401 pour un appel de script, un formulaire HTML est renvoyé vers la page d’où il vient', () => {
    const api = (headers: Record<string, string>) => thrown(() => requireUser({ ...ctx('/api/favorites/', null), request: new Request(`${ORIGIN}/api/favorites/`, { method: 'POST', headers }) }));
    const script = api({ accept: 'application/json' });
    expect([script.status, script.headers.get('location'), script.headers.get('cache-control')]).toEqual([401, null, 'private, no-store']);
    expect(api({}).status).toBe(401);
    const form = api({ accept: 'text/html,application/xhtml+xml', referer: `${ORIGIN}/fr/belgique/liege/cafe-1/?vue=carte` });
    expect([form.status, form.headers.get('location')]).toEqual([303, '/fr/connexion/?next=%2Ffr%2Fbelgique%2Fliege%2Fcafe-1%2F%3Fvue%3Dcarte']);
    // Jamais l'URL de l'API (404 en GET après connexion), jamais un autre site.
    for (const referer of ['https://evil.example/piege/', 'pas une url', '']) {
      expect(api({ accept: 'text/html', ...(referer && { referer }) }).headers.get('location')).toBe('/fr/connexion/?next=%2Ffr%2Fpassport%2F');
    }
  });

  it('un user sur /admin/ reçoit 403 ; editor/admin hiérarchisés', () => {
    expect(thrown(() => requireRole(ctx('/admin/', { id: 'u', role: 'user' }), 'admin')).status).toBe(403);
    expect(thrown(() => requireRole(ctx('/admin/', { id: 'e', role: 'editor' }), 'admin')).status).toBe(403);
    expect(requireRole(ctx('/admin/', { id: 'a', role: 'admin' }), 'editor').id).toBe('a');
  });

  it('requireCafeManager : 403 hors gestionnaire actif ou révoqué', async () => {
    const db = await seedWorld(2);
    await seedUser(db, 'm1');
    await db.insert(s.businessManagers).values([{ cafeId: 'k1', userId: 'm1', grantedAt: NOW }, { cafeId: 'k2', userId: 'm1', grantedAt: NOW, revokedAt: NOW }]).onConflictDoNothing();
    const c = ctx('/fr/owner/', { id: 'm1', role: 'user' });
    expect((await requireCafeManager(c, 'k1')).id).toBe('m1');
    await expect(requireCafeManager(c, 'k2')).rejects.toMatchObject({ response: { status: 403 } });
  });

  it('safeNext refuse les redirections externes', () => {
    expect(safeNext('/fr/favorites/')).toBe('/fr/favorites/');
    expect(safeNext('/fr/passport/journal/?annee=2026&vue=a%20b#v-1')).toBe('/fr/passport/journal/?annee=2026&vue=a%20b#v-1');
    expect(safeNext('/fr/../fr/./favorites/')).toBe('/fr/favorites/'); // rendu tel qu'une route le résoudra
    for (const bad of ['https://evil.example', '//evil.example', '/\\evil', '/\t/evil.example', '', null]) expect(safeNext(bad)).toBe('/fr/passport/');
    // Un segment « . » ou « .. » avalé à la résolution laissait `//hôte` dans le Location de onze routes.
    for (const bad of ['/.//evil.com', '/..//evil.com', '/%2e//evil.com', '/fr/..//evil.com', '/%2E%2e//evil.com/x?y=1']) {
      expect(safeNext(bad), bad).toBe('/fr/passport/');
      const back = new URL(safeNext(bad), 'https://wheres.coffee/api/friends/');
      expect(back.pathname + back.search, bad).toBe('/fr/passport/');
    }
  });
});

describe('lien magique', () => {
  it('lien valide → session en cookie HttpOnly; Secure; SameSite=Lax', async () => {
    expect((await requestLink('ok@example.com', '10.0.0.1')).status).toBe(200);
    const res = await verify(await lastToken('ok@example.com'));
    expect(res.status).toBe(302);
    expect(res.headers.get('location')).toContain('/fr/passport/');
    const cookie = res.headers.getSetCookie().find((c) => c.includes('session_token'))!;
    expect(cookie).toMatch(/HttpOnly/i);
    expect(cookie).toMatch(/Secure/i);
    expect(cookie).toMatch(/SameSite=Lax/i);
    const u = await getDb(env).query.user.findFirst({ where: (t, { eq }) => eq(t.email, 'ok@example.com') });
    expect(u?.role).toBe('user');
  });

  it('lien expiré (> 15 min) refusé, sans session', async () => {
    await requestLink('old@example.com', '10.0.0.2');
    const token = await lastToken('old@example.com');
    const row = await env.DB.prepare('SELECT identifier i, expires_at e, created_at c FROM verification ORDER BY created_at DESC LIMIT 1').first<{ i: string; e: number; c: number }>();
    expect(row!.i).not.toContain(token); // jeton stocké haché
    expect(row!.e - row!.c).toBeGreaterThanOrEqual(15 * 60 * 1000 - 1000);
    expect(row!.e - row!.c).toBeLessThanOrEqual(15 * 60 * 1000 + 1000);
    await env.DB.prepare('UPDATE verification SET expires_at = ? WHERE identifier = ?').bind(Date.now() - 1000, row!.i).run();
    const res = await verify(token);
    expect(res.headers.get('location')).toMatch(/erreur=lien|error=/);
    expect(res.headers.getSetCookie().some((c) => /session_token=[^;]+/.test(c) && !/Max-Age=0/i.test(c))).toBe(false);
  });

  it('par IP : une tablée de dix reçoit ses liens dans la même minute, le compteur est en base, la 16e demande attend', async () => {
    const statuses = [];
    for (let i = 0; i < 16; i++) statuses.push((await requestLink(`rl${i}@example.com`, '10.0.0.9')).status);
    expect(statuses.slice(0, 15).every((st) => st === 200)).toBe(true);
    expect(statuses[15]).toBe(429);
    expect(await env.DB.prepare("SELECT count c FROM rate_limit WHERE key LIKE '10.0.0.9%'").first()).toEqual({ c: 15 });
    expect((await requestLink('ailleurs@example.com', '10.0.0.10')).status).toBe(200); // une autre IP n'est pas touchée
  });

  it('par adresse : 5 liens par heure d’où qu’ils soient demandés ; la 6e demande est refusée avec l’attente, compte ou pas, et n’envoie rien', async () => {
    const mails = mailLog.mock.calls;
    const before = mails.length;
    await env.DB.prepare("INSERT INTO user (id, name, email, email_verified, created_at, updated_at) VALUES ('connu', 'Connu', 'connu@example.com', 1, 0, 0)").run();
    const refused = [];
    for (const [k, name] of ['cible', 'connu'].entries()) {
      for (let i = 0; i < 5; i++) expect((await requestLink(i % 2 ? `${name}+promo@Example.com` : `${name}@example.com`, `10.0.${2 + k}.${i}`)).status).toBe(200);
      await env.DB.prepare('UPDATE mail_sends SET since = ? WHERE count = ?').bind(Date.now() - 18.5 * 60 * 1000, MAIL_MAX).run();
      const res = await requestLink(`${name}@example.com`, `10.0.${2 + k}.5`);
      const wait = Number(res.headers.get('retry-after'));
      expect(wait).toBeGreaterThan(41 * 60);
      expect(wait).toBeLessThanOrEqual(41.5 * 60);
      refused.push([res.status, [...res.headers.keys()].sort(), await res.json()]);
    }
    expect(refused[0]).toEqual([429, expect.any(Array), { code: 'TOO_MANY_MAILS', message: 'Trop de demandes pour cette adresse. Réessaie dans 42\u00A0minutes.' }]);
    expect(refused[1]).toEqual(refused[0]); // avec un compte, exactement le même refus
    expect(mails.length - before).toBe(2 * MAIL_MAX);
    // L'adresse n'est pas gardée en clair ; passé l'heure, le compteur repart.
    expect(await env.DB.prepare("SELECT COUNT(*) n FROM mail_sends WHERE key LIKE '%cible%'").first()).toEqual({ n: 0 });
    await env.DB.prepare('UPDATE mail_sends SET since = ? WHERE count > ?').bind(Date.now() - 61 * 60 * 1000, MAIL_MAX).run();
    await requestLink('cible@example.com', '10.0.2.9');
    expect(mails.length - before).toBe(2 * MAIL_MAX + 1);
  });

  it('le rôle ne peut pas être fixé à l’inscription', async () => {
    const res = await requestLink('x@example.com', '10.0.0.3', { role: 'admin' });
    expect(res.status).toBeLessThan(500);
    await verify(await lastToken('x@example.com'));
    const u = await getDb(env).query.user.findFirst({ where: (t, { eq }) => eq(t.email, 'x@example.com') });
    expect(u?.role).toBe('user');
  });
});

describe('session (middleware)', () => {
  const DAY = 86_400_000;
  const COOKIE = '__Secure-better-auth.session_token';
  const PUBLIC = 'public, s-maxage=300';
  // Une page publique rendue derrière le middleware, comme en prod.
  const page = (cookie?: string, locals = {} as App.Locals) => onRequest({
    url: new URL(`${ORIGIN}/fr/`), request: new Request(`${ORIGIN}/fr/`, { headers: cookie ? { cookie } : {} }), locals, cookies: { get: () => undefined, set: () => {} },
  } as never, async () => new Response('ok', { headers: { 'cache-control': PUBLIC } })) as Promise<Response>;
  async function signIn(email: string, ip: string) {
    await requestLink(email, ip);
    const set = (await verify(await lastToken(email), ip)).headers.getSetCookie().find((c) => c.startsWith(`${COOKIE}=`))!;
    return set.split(';')[0];
  }
  const age = (email: string, created: number, expires: number) => env.DB.prepare('UPDATE session SET created_at = ?1, updated_at = ?1, expires_at = ?2 WHERE user_id = (SELECT id FROM user WHERE email = ?3)')
    .bind(created, expires, email).run();
  const expiry = async (email: string) => (await env.DB.prepare('SELECT expires_at e FROM session WHERE user_id = (SELECT id FROM user WHERE email = ?)').bind(email).first<{ e: number }>())!.e;

  it('invité sans cookie : aucune lecture de session, la page reste en cache public, jamais encadrable', async () => {
    const res = await page();
    expect(res.headers.get('content-security-policy')).toBe("frame-ancestors 'none'");
    expect(res.headers.get('cache-control')).toBe(PUBLIC);
    expect(res.headers.getSetCookie()).toEqual([]);
  });

  it('session du jour : pas de nouveau cookie, réponse privée', async () => {
    const res = await page(await signIn('frais@example.com', '10.0.1.1'));
    expect(res.headers.getSetCookie()).toEqual([]);
    expect(res.headers.get('cache-control')).toBe('private, no-store');
  });

  it('session vieillie de deux jours : le cookie est renvoyé pour 30 jours, jamais dans une réponse publique', async () => {
    const cookie = await signIn('habitue@example.com', '10.0.1.2');
    await age('habitue@example.com', Date.now() - 2 * DAY, Date.now() + 28 * DAY);
    const res = await page(cookie);
    const set = res.headers.getSetCookie();
    expect(set).toHaveLength(1);
    expect(set[0].split(';')[0]).toBe(cookie); // même nom, même jeton : seule l'échéance bouge
    expect(set[0]).toMatch(/Max-Age=2592000/);
    for (const attr of [/Path=\//, /HttpOnly/i, /Secure/i, /SameSite=Lax/i]) expect(set[0]).toMatch(attr);
    expect(res.headers.get('cache-control')).toBe('private, no-store');
    expect(Math.abs(await expiry('habitue@example.com') - Date.now() - 30 * DAY)).toBeLessThan(60_000);
  });

  it('session ouverte avant le passage à 30 jours (échéance à 7 jours) : toujours valable, prolongée à la visite suivante', async () => {
    const cookie = await signIn('ancien@example.com', '10.0.1.3');
    await age('ancien@example.com', Date.now() - 3 * DAY, Date.now() + 4 * DAY);
    const locals = {} as App.Locals;
    const res = await page(cookie, locals);
    expect(locals.user?.email).toBe('ancien@example.com');
    expect(Math.abs(+locals.sessionStart! - (Date.now() - 3 * DAY))).toBeLessThan(60_000); // la date de connexion ne bouge pas quand la session est prolongée
    expect(res.headers.getSetCookie()[0].split(';')[0]).toBe(cookie);
    expect(await expiry('ancien@example.com')).toBeGreaterThan(Date.now() + 29 * DAY);
  });

  it('la base ne répond pas : 503 à réessayer, jamais 404 ni en cache', async () => {
    const log = vi.spyOn(console, 'error').mockImplementation(() => {});
    const res = await onRequest({ url: new URL(`${ORIGIN}/fr/belgique/liege/`), request: new Request(`${ORIGIN}/fr/belgique/liege/`), locals: {}, cookies: { get: () => undefined } } as never, async () => { throw new Error('D1'); }) as Response;
    expect([res.status, res.headers.get('retry-after'), res.headers.get('cache-control')]).toEqual([503, '30', 'private, no-store']);
    expect(log).toHaveBeenCalled();
    log.mockRestore();
  });
  it('écran lu par le routeur : jamais gardé par le navigateur ; lu d’avance, une page à annonce unique le dit ; une action change wc_rev', async () => {
    const cookie = await signIn('avance@example.com', '10.0.1.9');
    const call = (path: string, init: RequestInit = {}, live = false) => onRequest({
      url: new URL(ORIGIN + path), request: new Request(ORIGIN + path, { ...init, headers: { cookie, ...init.headers } }), locals: { live } as App.Locals, cookies: { get: () => undefined, set: () => {} },
    } as never, async () => new Response('ok', { headers: { 'cache-control': PUBLIC } })) as Promise<Response>;
    const ahead = { headers: { 'x-wc-ahead': '1' } };
    for (const init of [ahead, { headers: { 'x-wc-nav': '1' } }, {}]) expect((await call('/fr/explore/', init)).headers.get('cache-control')).toBe('private, no-store');
    expect((await call('/fr/explore/', ahead)).headers.get('x-wc-live')).toBeNull();
    expect((await call('/fr/passport/', ahead, true)).headers.get('x-wc-live')).toBe('1');
    const post = await call('/api/likes/', { method: 'POST' });
    expect(post.headers.getSetCookie().some((c) => c.startsWith('wc_rev=') && c.includes('Max-Age=300'))).toBe(true);
    expect(post.headers.get('cache-control')).toBe('private, no-store');
  });

  it('cookie périmé : effacé, réponse privée, membre traité comme invité', async () => {
    const cookie = await signIn('parti@example.com', '10.0.1.4');
    await env.DB.prepare("DELETE FROM session WHERE user_id = (SELECT id FROM user WHERE email = 'parti@example.com')").run();
    const res = await page(cookie);
    expect(res.headers.getSetCookie().some((c) => c.startsWith(`${COOKIE}=;`) && /Max-Age=0/i.test(c))).toBe(true);
    expect(res.headers.get('cache-control')).toBe('private, no-store');
  });

  // Une lecture de l'app derrière le vrai middleware, avec la vraie route.
  const api = (path: string, cookie: string, day?: string, method = 'GET') => {
    const route = path.startsWith('/api/favorites/') ? favorites : path.startsWith('/api/visits/') ? visits : me, jar: string[] = [];
    const c = { url: new URL(ORIGIN + path), request: new Request(ORIGIN + path, { method, headers: { cookie } }), locals: {} as App.Locals, params: {}, cookies: { get: () => (day ? { value: day } : undefined), set: (k: string, v: string) => { jar.push(`${k}=${v}`); } } };
    return (onRequest(c as never, async () => route(c as never)) as Promise<Response>).then((res) => ({ res, jar }));
  };
  it('réponse déjà « private » d’un membre : la durée de la route reste (image d’un sticker secret)', async () => {
    const cookie = await signIn('garde@example.com', '10.0.1.8'), path = '/api/me/secrets/x.png';
    const via = (value: string) => onRequest({ url: new URL(ORIGIN + path), request: new Request(ORIGIN + path, { headers: { cookie } }), locals: {} as App.Locals, cookies: { get: () => undefined, set: () => {} } } as never, async () => new Response('ok', { headers: { 'cache-control': value } })) as Promise<Response>;
    for (const value of ['private, max-age=86400', 'private, no-store']) expect((await via(value)).headers.get('cache-control')).toBe(value);
  });

  it('panne de lecture de session : les lectures qui disent `signedIn` répondent 503, jamais « déconnecté »', async () => {
    const cookie = await signIn('coupure@example.com', '10.0.1.6'), prepare = env.DB.prepare.bind(env.DB);
    const log = vi.spyOn(console, 'error').mockImplementation(() => {});
    for (const [path, method] of [['/api/me/'], ['/api/me/', 'POST'], ['/api/favorites/?ids=a'], ['/api/visits/?cafeId=a']]) {
      expect(await (await api(path, cookie, undefined, method)).res.json(), path).toMatchObject({ signedIn: true });
      const down = vi.spyOn(env.DB, 'prepare').mockImplementation((q) => { if (/"?session"?/.test(q)) throw new Error('D1 indisponible'); return prepare(q); });
      const { res } = await api(path, cookie, undefined, method);
      down.mockRestore();
      expect([res.status, res.headers.get('cache-control'), await res.json()], path).toEqual([503, 'private, no-store', { error: 'indisponible' }]);
    }
    log.mockRestore();
    expect(await (await api('/api/me/', 'autre=1')).res.json()).toEqual({ signedIn: false }); // sans session : bien déconnecté
  });

  it('panne de lecture de session : les avis ne sont pas rendus comme à un invité, ceux d’un auteur bloqué ressortiraient', async () => {
    const cookie = await signIn('avis@example.com', '10.0.1.10'), path = '/api/reviews/?cafeId=a', log = vi.spyOn(console, 'error').mockImplementation(() => {});
    const read = () => onRequest({ url: new URL(ORIGIN + path), request: new Request(ORIGIN + path, { headers: { cookie } }), locals: {} as App.Locals, cookies: { get: () => undefined, set: () => {} } } as never, async (c?: unknown) => reviews((c ?? { url: new URL(ORIGIN + path), locals: {} }) as never)) as Promise<Response>;
    expect((await read()).status).toBe(200);
    const broken = vi.spyOn(getAuth(env, ORIGIN).api, 'getSession').mockRejectedValueOnce(new Error('D1 indisponible'));
    expect((await read()).status).toBe(503);
    broken.mockRestore(); log.mockRestore();
  });

  it('panne de lecture de session : export, collection des widgets, page d’un membre, classement, espace gérant et gestion en 503, jamais 401 ni invité', async () => {
    const cookie = await signIn('export@example.com', '10.0.1.11'), log = vi.spyOn(console, 'error').mockImplementation(() => {});
    for (const path of ['/api/account/export/', '/api/stickers.json', '/api/members/lea/', '/api/leaderboard/', '/api/claims/?cafeId=a', '/api/owner/', '/api/owner/a/', '/api/gestion/contributions/', '/api/gestion/historique/']) {
      const next = vi.fn(async () => new Response('ok'));
      const read = () => onRequest({ url: new URL(ORIGIN + path), request: new Request(ORIGIN + path, { headers: { cookie } }), locals: {} as App.Locals, cookies: { get: () => undefined, set: () => {} } } as never, next) as Promise<Response>;
      expect((await read()).status, path).toBe(200);
      const broken = vi.spyOn(getAuth(env, ORIGIN).api, 'getSession').mockRejectedValueOnce(new Error('D1 indisponible'));
      expect((await read()).status, path).toBe(503);
      expect(next, path).toHaveBeenCalledTimes(1);
      broken.mockRestore();
    }
    log.mockRestore();
  });

  it('écriture d’un script pendant une panne de session : 503, jamais 401 (l’app oublierait le membre)', async () => {
    const guard = (locals: object) => { try { requireUser({ url: new URL(`${ORIGIN}/api/favorites/`), locals: locals as App.Locals }); } catch (e) { if (e instanceof HttpError) return e.response; } throw new Error('aucune réponse levée'); };
    expect(guard({ user: null }).status).toBe(401);
    const down = guard({ user: null, authDown: true });
    expect([down.status, down.headers.get('retry-after'), down.headers.get('cache-control')]).toEqual([503, '30', 'private, no-store']);
  });

  it('jour d’activité : un écran natif (/api/me/) le note, une fois par jour ; les autres lectures non', async () => {
    const cookie = await signIn('natif@example.com', '10.0.1.7');
    const days = async () => (await env.DB.prepare("SELECT COUNT(*) n FROM activity_days WHERE user_id = (SELECT id FROM user WHERE email = 'natif@example.com')").first<{ n: number }>())!.n;
    await api('/api/favorites/?ids=a', cookie);
    expect(await days()).toBe(0);
    const { jar } = await api('/api/me/', cookie);
    expect([await days(), jar.length]).toEqual([1, 1]);
    expect((await api('/api/me/', cookie, jar[0].split('=')[1])).jar).toEqual([]);
    await api('/api/me/', cookie);
    expect(await days()).toBe(1);
  });

  it('panne de lecture de session : journalisée sans le cookie, la page est servie en invité', async () => {
    const cookie = await signIn('panne@example.com', '10.0.1.5');
    const log = vi.spyOn(console, 'error').mockImplementation(() => {});
    const broken = vi.spyOn(getAuth(env, ORIGIN).api, 'getSession').mockRejectedValueOnce(new Error('D1 indisponible'));
    const res = await page(cookie);
    broken.mockRestore();
    expect(res.status).toBe(200);
    expect(log.mock.calls.some((c) => String(c[0]).includes('lecture de session impossible'))).toBe(true);
    expect(JSON.stringify(log.mock.calls)).not.toContain(cookie.split('=')[1]);
    log.mockRestore();
  });

  it('balise du compte (wc-me) : remplie pour un membre, vide pour un invité, absente quand la session est illisible', async () => {
    const cookie = await signIn('balise@example.com', '10.0.1.9'), log = vi.spyOn(console, 'error').mockImplementation(() => {});
    const tag = async (jar?: string) => {
      const locals = {} as App.Locals, res = await page(jar, locals);
      return [accountTag(locals), res.headers.get('cache-control')];
    };
    const { id } = (await env.DB.prepare("SELECT id FROM user WHERE email = 'balise@example.com'").first<{ id: string }>())!;
    expect(await tag(cookie)).toEqual([id.slice(0, 8), 'private, no-store']);
    expect(await tag()).toEqual(['', PUBLIC]);
    const broken = vi.spyOn(getAuth(env, ORIGIN).api, 'getSession').mockRejectedValueOnce(new Error('D1 indisponible'));
    expect(await tag(cookie)).toEqual([null, 'private, no-store']); // une page d'invité rendue par erreur ne va pas dans un cache partagé
    broken.mockRestore(); log.mockRestore();
    await env.DB.prepare('DELETE FROM session WHERE user_id = ?').bind(id).run();
    expect((await tag(cookie))[0]).toBe(''); // session terminée : bien un invité
  });

  // Les routes sont lues dans src/pages/api : une nouvelle route d'écriture entre d'elle-même dans le balayage.
  const files = import.meta.glob<string>('../../src/pages/api/**/*.ts', { query: '?raw', import: 'default', eager: true });
  const writes = Object.entries(files).filter(([f]) => !f.includes('/api/auth/')).flatMap(([f, code]) => [...code.matchAll(/export (?:const|(?:async )?function) (POST|PUT|PATCH|DELETE|ALL)\b/g)]
    .map(([, m]) => ({ method: m === 'ALL' ? 'POST' : m, path: f.replace('../../src/pages', '').replace(/(\/index)?\.ts$/, '/').replace(/\[[^\]]+\]/g, 'x') })));
  const write = async (method: string, path: string, headers: Record<string, string>) => {
    let reached = false;
    const res = await onRequest({ url: new URL(ORIGIN + path), request: new Request(ORIGIN + path, { method, headers }), locals: {} as App.Locals, cookies: { get: () => undefined, set: () => {} } } as never,
      async () => { reached = true; return new Response('ok'); }) as Response;
    return { status: res.status, reached, error: res.status === 200 ? undefined : (await res.json<{ error: string }>()).error, rev: res.headers.getSetCookie().some((c) => c.startsWith('wc_rev=')) };
  };

  it('x-wc-who : toute écriture préparée pour un autre compte, ou sans session, est refusée avant la route', async () => {
    const cookie = await signIn('entete@example.com', '10.0.1.10');
    const me = (await env.DB.prepare("SELECT id FROM user WHERE email = 'entete@example.com'").first<{ id: string }>())!.id.slice(0, 8);
    const refused = { status: 409, reached: false, error: 'autre_compte', rev: false }, passed = { status: 200, reached: true, error: undefined, rev: true };
    expect(writes.length).toBeGreaterThan(25);
    expect(writes).toContainEqual({ method: 'POST', path: '/api/account/delete/' });
    for (const { method, path } of writes) {
      const at = `${method} ${path}`;
      expect(await write(method, path, { cookie, 'x-wc-who': 'autre123' }), at).toEqual(refused);
      expect(await write(method, path, { 'x-wc-who': me }), `${at}, sans session`).toEqual(refused);
      expect(await write(method, path, { cookie, 'x-wc-who': me }), `${at}, bon compte`).toEqual(passed);
      expect(await write(method, path, { cookie }), `${at}, sans en-tête`).toEqual(passed);
    }
  }, 30_000);

  it('x-wc-who : une panne de session répond 503, jamais « autre compte » ; Better Auth et les lectures ne sont pas concernés', async () => {
    const cookie = await signIn('entete-panne@example.com', '10.0.1.11'), log = vi.spyOn(console, 'error').mockImplementation(() => {});
    const broken = vi.spyOn(getAuth(env, ORIGIN).api, 'getSession').mockRejectedValueOnce(new Error('D1 indisponible'));
    expect(await write('POST', '/api/visits/', { cookie, 'x-wc-who': 'autre123' })).toEqual({ status: 503, reached: false, error: 'indisponible', rev: false });
    broken.mockRestore(); log.mockRestore();
    expect((await write('POST', '/api/auth/sign-out/', { cookie, 'x-wc-who': 'autre123' })).reached).toBe(true);
    expect((await write('GET', '/api/me/', { cookie, 'x-wc-who': 'autre123' })).reached).toBe(true);
  });
});

describe('contrôle d’origine (middleware)', () => {
  const send = async (method: string, headers: Record<string, string>) => {
    let reached = false;
    const url = `${ORIGIN}/api/account/delete/`;
    const res = await onRequest({ url: new URL(url), request: new Request(url, { method, headers }), locals: {} as App.Locals, cookies: { get: () => undefined, set: () => {} } } as never,
      async () => { reached = true; return new Response('ok'); }) as Response;
    return [res.status, reached];
  };

  it('une écriture venue d’un autre site est refusée avant la route, quel que soit le type de contenu', async () => {
    for (const headers of <Record<string, string>[]>[
      { 'sec-fetch-site': 'cross-site', 'content-type': 'application/json' },
      { 'sec-fetch-site': 'same-site' },
      { origin: 'https://evil.example', 'content-type': 'application/json' },
      { origin: 'https://evil.example' }, // sans corps
      { origin: 'null', 'content-type': 'text/plain' },
    ]) for (const method of ['POST', 'PUT', 'DELETE']) expect(await send(method, headers), JSON.stringify(headers)).toEqual([403, false]);
  });

  it('le site lui-même, un outil sans en-tête d’origine et les lectures passent', async () => {
    for (const headers of <Record<string, string>[]>[{ 'sec-fetch-site': 'same-origin', origin: ORIGIN }, { origin: ORIGIN, 'content-type': 'application/json' }, { 'sec-fetch-site': 'none' }, {}]) {
      expect(await send('POST', headers), JSON.stringify(headers)).toEqual([200, true]);
    }
    for (const method of ['GET', 'HEAD', 'OPTIONS']) expect(await send(method, { 'sec-fetch-site': 'cross-site', origin: 'https://evil.example' })).toEqual([200, true]);
  });
});

describe('envoi des e-mails', () => {
  it('hors dev, un binding EMAIL manquant est une erreur : ni lien ni code dans les journaux', async () => {
    const { sendMail } = await import('../../src/lib/email');
    const logs = (['log', 'warn', 'error'] as const).map((m) => vi.spyOn(console, m).mockImplementation(() => {}));
    vi.stubEnv('DEV', false);
    try {
      await expect(sendMail({ to: 'muet@example.com', subject: 'Ton lien', html: `${ORIGIN}/api/auth/magic-link/verify?token=SECRET`, text: 'code 123456' })).rejects.toThrow('binding EMAIL manquant');
      expect(logs.flatMap((l) => l.mock.calls)).toEqual([]);
      expect(sent.has('muet@example.com')).toBe(false); // console.info (espion du haut du fichier) n'a rien reçu non plus
    } finally {
      vi.unstubAllEnvs();
      logs.forEach((l) => l.mockRestore());
    }
  });
});
