// Socle CLI des scripts ops : `npx tsx scripts/ops/<cmd>.ts --env dev|prod …`.
// dev = D1/R2 locaux (.wrangler/state, comme `wrangler dev`) ; prod = bindings distants (wrangler login requis).
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { getPlatformProxy, unstable_readConfig } from 'wrangler';
import { getDb, type Db } from '../../src/db/client';
import { OpsError } from './ops';
import { assertReleased } from './_released';

/** Base et photos : `dev` = locales, `prod` = distantes (connexion wrangler du Mac). À fermer avec `dispose()`. */
export const connect = (target: 'dev' | 'prod') => getPlatformProxy<Env>(target === 'prod' ? { configPath: remoteConfig(), remoteBindings: true } : {});

type Ctx = { db: Db; env: Env; args: Record<string, string | boolean | undefined>; positionals: string[] };

/** `reads` : ce lancement ne fait que lire ou simuler. Sans lui, en production, le dossier doit être identique à `main`. */
export async function run(usage: string, options: Record<string, { type: 'string' | 'boolean' }>, fn: (ctx: Ctx) => Promise<unknown>, reads: (args: Ctx['args'], positionals: string[]) => boolean = () => false) {
  const { values, positionals } = parseArgs({ options: { env: { type: 'string', default: 'dev' }, help: { type: 'boolean' }, ...options }, allowPositionals: true });
  if (values.help) { console.log(usage); return; }
  if (values.env !== 'dev' && values.env !== 'prod') { console.error(`--env dev|prod\n${usage}`); process.exit(2); }
  if (values.env === 'prod' && !reads(values, positionals)) {
    try { assertReleased(); } catch (e) { if (!(e instanceof OpsError)) throw e; console.error(`✗ ${e.message}`); process.exit(1); }
  }
  const proxy = await connect(values.env);
  try {
    const out = await fn({ db: getDb(proxy.env), env: proxy.env, args: values, positionals });
    if (out !== undefined) console.log(JSON.stringify(out, null, 2));
  } catch (e) {
    if (e instanceof OpsError) { console.error(`✗ ${e.message}`); process.exitCode = 1; } else throw e;
  } finally {
    await proxy.dispose();
  }
}

/** Config temporaire : bindings DB et MEDIA de l'env production, marqués remote. */
function remoteConfig(): string {
  const root = path.resolve(import.meta.dirname, '../..');
  const c = unstable_readConfig({ config: path.join(root, 'wrangler.jsonc'), env: 'production' });
  const db = c.d1_databases.find((d) => d.binding === 'DB')!;
  const r2 = c.r2_buckets.find((b) => b.binding === 'MEDIA')!;
  const out = path.join(root, '.wrangler/ops-prod.json');
  mkdirSync(path.dirname(out), { recursive: true });
  writeFileSync(out, JSON.stringify({
    name: 'wheres-coffee-ops', compatibility_date: c.compatibility_date,
    d1_databases: [{ binding: 'DB', database_name: db.database_name, database_id: db.database_id, remote: true }],
    r2_buckets: [{ binding: 'MEDIA', bucket_name: r2.bucket_name, remote: true }],
  }));
  return out;
}

export function required(v: unknown, name: string): string {
  if (typeof v !== 'string' || !v) throw new OpsError(`--${name} est requis`);
  return v;
}
