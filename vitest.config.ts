import path from 'node:path';
import { defineConfig } from 'vitest/config';
import { cloudflareTest, readD1Migrations } from '@cloudflare/vitest-plugin';

export default defineConfig({
  plugins: [
    cloudflareTest(async () => ({
      // Pas de `main` : on teste les modules (domaine, schéma), pas le Worker Astro.
      miniflare: {
        compatibilityDate: '2026-12-01',
        compatibilityFlags: ['nodejs_compat'],
        d1Databases: ['DB'],
        r2Buckets: ['MEDIA'],
        bindings: {
          TEST_MIGRATIONS: await readD1Migrations(path.join(import.meta.dirname, 'migrations')),
          PUBLIC_SITE_URL: 'https://wheres.coffee',
          BETTER_AUTH_SECRET: 'test-secret-not-for-prod-0123456789abcdef',
          LIKE_SALT: 'test-like-salt',
        },
      },
    })),
  ],
  test: {
    include: ['tests/unit/**/*.test.ts', 'tests/integration/**/*.test.ts'],
    // Sans cela vitest vide tout .css importé, même en ?raw : design-tokens.test.ts compare design/tokens.json à ce fichier.
    css: { include: /src\/styles\/tokens\.css/ },
  },
});
