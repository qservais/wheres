// Liens universels de l'app mobile (coffee.wheres.app) : fichiers d'association lus par iOS et Android.
export interface AppLinksEnv { APPLE_TEAM_ID?: string; ANDROID_CERT_SHA256?: string }

const APP_ID = 'coffee.wheres.app';

/** Réponse pour un chemin `/.well-known/` d'association (404 tant que la variable n'est pas définie), `null` pour tout autre chemin. */
export function appLinks(pathname: string, env: AppLinksEnv): Response | null {
  let body: unknown;
  if (pathname === '/.well-known/apple-app-site-association') {
    body = env.APPLE_TEAM_ID && {
      applinks: {
        details: [{
          appIDs: [`${env.APPLE_TEAM_ID}.${APP_ID}`],
          // Le premier motif qui correspond gagne : le lien magique s'ouvre dans l'app (la session y arrive), le reste de l'API jamais.
          // La désinscription du récap reste au navigateur : elle marche sans être connecté, et l'app n'a pas cet écran.
          components: [{ '/': '/api/auth/magic-link/verify*' }, { '/': '/api/*', exclude: true }, { '/': '/??/desabonnement*', exclude: true }, { '/': '/*' }],
        }],
      },
    };
  } else if (pathname === '/.well-known/assetlinks.json') {
    const fingerprints = (env.ANDROID_CERT_SHA256 ?? '').split(',').map((f) => f.trim()).filter(Boolean);
    body = fingerprints.length > 0 && [{
      relation: ['delegate_permission/common.handle_all_urls'],
      target: { namespace: 'android_app', package_name: APP_ID, sha256_cert_fingerprints: fingerprints },
    }];
  } else return null;
  return body ? Response.json(body) : new Response(null, { status: 404 });
}
