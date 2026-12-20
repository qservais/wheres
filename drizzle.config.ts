import { defineConfig } from 'drizzle-kit';

// Génère seulement le SQL ; l'application passe par `wrangler d1 migrations apply`.
export default defineConfig({
  dialect: 'sqlite',
  schema: './src/db/schema.ts',
  out: './migrations',
});
