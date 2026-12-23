// @ts-check
import { defineConfig } from 'astro/config';
import cloudflare from '@astrojs/cloudflare';

export default defineConfig({
  site: 'https://wheres.coffee',
  output: 'server',
  trailingSlash: 'always',
  // Better Auth gère les sessions : pas de session Astro (évite le binding KV SESSION).
  session: false,
  redirects: { '/': '/fr/' },
  devToolbar: { enabled: false },
  prefetch: false, // ClientRouter lirait tous les liens survolés : le routeur s'en charge, une fois et sans gaspiller
  adapter: cloudflare({ imageService: 'passthrough' }),
  server: { port: 4321 },
  vite: {
    // Repère de version, comparé entre deux pages par le routeur (src/scripts/router.ts).
    define: { __WC_BUILD__: JSON.stringify(Date.now().toString(36)) },
    // Un script mis en ligne dans le HTML serait marqué « déjà joué » par une page seulement lue d'avance (router.ts, assets).
    build: { assetsInlineLimit: (path) => (/\.[jt]s$/.test(path) ? false : undefined) },
    plugins: [{
      // Dev : Better Auth appelle /api/auth/… sans barre finale (callback Google déclaré ainsi) ;
      // on l'ajoute avant le contrôle trailingSlash d'Astro. En prod, src/worker.ts route ces chemins.
      name: 'wc:auth-trailing-slash',
      configureServer(server) {
        return () => server.middlewares.stack.unshift({
          route: '',
          /** @type {import('vite').Connect.NextHandleFunction} */
          handle: (req, _res, next) => {
            const [path, query = ''] = (req.url ?? '').split('?');
            if (path.startsWith('/api/auth/') && !path.endsWith('/')) req.url = `${path}/${query && `?${query}`}`;
            next();
          },
        });
      },
    }],
  },
});
