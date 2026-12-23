import { drizzle, type DrizzleD1Database } from 'drizzle-orm/d1';
import * as schema from './schema';

export type Db = DrizzleD1Database<typeof schema> & { $client: D1Database };

/** D1 refuse plus de 100 paramètres liés par requête : une liste `inArray` passe par paquets de 90, le reste aux autres paramètres. */
export const chunks = <T>(xs: T[], n = 90): T[][] => Array.from({ length: Math.ceil(xs.length / n) }, (_, i) => xs.slice(i * n, (i + 1) * n));

export function getDb(env: { DB: D1Database }): Db {
  return drizzle(env.DB, { schema });
}
