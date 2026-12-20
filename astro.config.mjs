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
});
