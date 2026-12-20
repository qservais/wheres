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
  adapter: cloudflare({ imageService: 'passthrough' }),
  server: { port: 4321 },
  vite: {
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
