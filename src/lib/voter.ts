// Votant des likes et des signalements, et limite de débit par IP, partagés par les routes publiques.
import { env } from 'cloudflare:workers';
import { anonVoter, LIKE_COOKIE } from '../domain/likes';

/** Limiteur par clé (IP) sur une fenêtre fixe. Renvoie true si la requête dépasse la limite. */
export function rateLimiter(max: number, windowMs = 60_000) {
  // shortcut: compteur en mémoire par isolat Worker (comme le rateLimit de Better Auth) ; passer à une table ou au Rate Limiting de Cloudflare si abus constaté.
  const hits = new Map<string, { n: number; until: number }>();
  return (ip: string, now = Date.now()): boolean => {
    const h = hits.get(ip);
    if (!h || h.until < now) {
      if (hits.size > 10_000) hits.clear();
      hits.set(ip, { n: 1, until: now + windowMs });
      return false;
    }
    return ++h.n > max;
  };
}

export const clientIp = (req: Request) => req.headers.get('cf-connecting-ip') ?? 'local';
export const tooMany = () => new Response('Trop de requêtes', { status: 429, headers: { 'retry-after': '60' } });

const cookieId = (req: Request) => /(?:^|;\s*)wc_like=([A-Za-z0-9-]{36})(?:;|$)/.exec(req.headers.get('cookie') ?? '')?.[1] ?? null;

function salt(): string {
  if (!env.LIKE_SALT) throw new Error('LIKE_SALT manquant');
  return env.LIKE_SALT;
}

/** Votant existant (`u:<id>`, `a:<hash>` si cookie, sinon null), sans poser de cookie. */
export async function currentVoter(req: Request, user: { id: string } | null | undefined): Promise<string | null> {
  if (user) return `u:${user.id}`;
  const anonId = cookieId(req);
  return anonId ? anonVoter(anonId, salt()) : null;
}

/** Votant pour une écriture ; crée l'identifiant anonyme au besoin. Poser `setCookie` sur la réponse s'il est présent. */
export async function voterFor(req: Request, user: { id: string } | null | undefined): Promise<{ voter: string; setCookie: string | null }> {
  const voter = await currentVoter(req, user);
  if (voter) return { voter, setCookie: null };
  const anonId = crypto.randomUUID();
  return { voter: await anonVoter(anonId, salt()), setCookie: `${LIKE_COOKIE}=${anonId}; Max-Age=31536000; Path=/; HttpOnly; Secure; SameSite=Lax` };
}
