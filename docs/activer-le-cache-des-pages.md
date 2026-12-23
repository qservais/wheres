# Activer le cache des pages

État au 23/12/2026 : rien n'est activé. Les pages publiques envoient `Cache-Control: public, s-maxage=300` à un invité, mais un Worker passe avant le cache de Cloudflare : chaque requête est rendue (aucun `cf-cache-status` en prod sur le HTML). Cette note reprend la méthode retenue par la revue Workers du 23/12/2026. Elle n'a jamais été exécutée : tout se valide sur une préversion avant la prod.

## Ce qui le rend possible

Pour un invité, aucun rendu serveur d'une page publique ne dépend de l'utilisateur, d'un cookie ou de l'User-Agent, et le middleware répond `private, no-store` à tout membre. Tant que cette règle tient, une page rendue pour un invité peut être servie à tous les invités.

## Méthode : Workers Cache derrière une passerelle

Le réglage Workers Cache (`cache.enabled`, wrangler 4.107 ou plus) fait consulter le cache avant de lancer le Worker et respecte `s-maxage`. Sa clé contient le chemin, la chaîne de requête et la version du Worker, jamais les cookies. On le place donc derrière une passerelle :

- le point d'entrée par défaut tourne à chaque requête, cache coupé, et trie ;
- un point d'entrée nommé `PublicPages`, cache actif, ne reçoit que les lectures d'invités, cookies retirés.

`wrangler.jsonc`, dans `env.production` :

```jsonc
"cache": { "enabled": true },
"exports": {
  "default": { "type": "worker", "cache": { "enabled": false } },
  "PublicPages": { "type": "worker", "cache": { "enabled": true } }
}
```

`src/worker.ts` :

```ts
import { WorkerEntrypoint } from 'cloudflare:workers';

/** Rendu partagé des invités, derrière le cache du Worker. Ne reçoit jamais de cookie : il ne peut pas rendre la page d'un membre. */
export class PublicPages extends WorkerEntrypoint<Env> {
  async fetch(request: Request): Promise<Response> {
    const res = await handle(request, this.env, this.ctx);
    if (/\bpublic\b/.test(res.headers.get('cache-control') ?? '')) return res;
    // Sans intention déclarée, Workers Cache garderait un 200 deux heures : seules les réponses `public` y entrent.
    const out = new Response(res.body, res);
    out.headers.set('cloudflare-cdn-cache-control', 'no-store');
    return out;
  }
}
```

Et à la fin du `fetch` par défaut, à la place de l'appel direct à `handle` :

```ts
// Même test de session que src/middleware.ts. Membre, écriture ou API : rendu direct, jamais lu ni écrit dans le cache.
const member = request.headers.get('cookie')?.includes('session_token');
if (member || (request.method !== 'GET' && request.method !== 'HEAD') || url.pathname.startsWith('/api/')) return handle(request, env, ctx);
const guest = new Request(request);
guest.headers.delete('cookie'); // un invité peut porter d'autres cookies (wc_like) : le rendu en cache ne dépend d'aucun
return ctx.exports.PublicPages.fetch(guest);
```

Puis `npx wrangler types` pour le type de `ctx.exports`.

## Pièges

- `cache.enabled` seul, sans passerelle : le cache répond avant le middleware, un membre reçoit la page d'un invité.
- Une réponse 200 sans `Cache-Control` est gardée deux heures d'office, une 404 trois minutes (méthode, conditions, confidentialité, mentions légales, profil, page 404) : d'où le `no-store` posé par `PublicPages` sur tout ce qui n'est pas `public`.
- Ne pas passer par `cacheCloudflare()` ni `Astro.cache.set()` : l'adaptateur pose `Cloudflare-CDN-Cache-Control` après le middleware, et cet en-tête l'emporte sur `private, no-store`. La page d'un membre deviendrait stockable.
- Ne pas mettre le HTML dans `caches.default` : le Worker tourne quand même, le cache est propre à chaque centre de données, sa clé ignore la version du Worker, et la zone allonge à 4 heures le cache du navigateur.
- Ne pas ajouter `cross_version_cache` : après un déploiement, du HTML de l'ancienne version pointerait vers des fichiers `/_astro/` disparus. Prix accepté : le cache repart à froid à chaque déploiement.
- Le test `session_token` de la passerelle doit rester le même que celui du middleware.
- Facturation : cache activé, toutes les requêtes du Worker sont facturées, fichiers statiques compris.
- Local et tests : Workers Cache n'existe ni dans `astro dev` ni dans vitest. Seule une préversion le montre.

## Les quatre vérifications sur une préversion

Deux fois chacune, en remplaçant l'hôte par celui de la préversion :

```sh
curl -sI https://HOTE/fr/ | grep -iE 'cf-cache-status|cache-control'           # MISS puis HIT, cache-control inchangé
curl -sI https://HOTE/fr/methode/ | grep -i cf-cache-status                    # BYPASS : pas de Cache-Control public
curl -sI https://HOTE/fr/passport/ | grep -i cf-cache-status                   # BYPASS : page de membre
curl -sI -H 'cookie: x.session_token=faux' https://HOTE/fr/ | grep -ci cf-cache-status   # 0 : un membre ne consulte jamais le cache
```

Puis, connecté dans un navigateur juste après qu'un invité a chargé `/fr/` : l'accueil montre bien la partie du membre. Une fois en prod et vérifié, mettre à jour la règle de `CLAUDE.md` et les commentaires qui parlent du cache (`ThemePage.astro`, `HowItWorks.astro`, `cafe-badges.ts`).
