// Socle CLI des scripts ops : `npx tsx scripts/ops/<cmd>.ts --env dev|prod …`.
// dev = D1/R2 locaux (.wrangler/state, comme `wrangler dev`) ; prod = bindings distants (wrangler login requis).
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { getPlatformProxy, unstable_readConfig } from 'wrangler';
import { getDb, type Db } from '../../src/db/client';
import { OpsError } from './ops';
import { confirmed } from '../../src/domain/ops/engine';
import { assertReleased } from './_released';

/** Base et photos : `dev` = locales, `prod` = distantes (connexion wrangler du Mac). Hors lecture, la production exige un dossier identique à `main`. À fermer avec `dispose()`. */
export const connect = (target: 'dev' | 'prod', o: { lecture?: boolean } = {}) => {
  if (target === 'prod' && !o.lecture) assertReleased();
  return getPlatformProxy<Env>(target === 'prod' ? { configPath: remoteConfig(), remoteBindings: true } : {});
};

type Args = Record<string, string | boolean | undefined>;
type Ctx = { db: Db; env: Env; args: Args; positionals: string[] };
/** `lecture` : ne change rien. `courante` : écrit sans confirmation, rien d'éditorial. `confirmer` : montre d'abord, n'écrit qu'avec `wc.ts confirmer`. */
export type Mode = 'lecture' | 'courante' | 'confirmer';

let code: string | undefined;
/** Réservé à `scripts/wc.ts confirmer` : la seule porte que la demande d'accord de Claude Code reconnaît. */
export const confirmWith = (c: string) => { code = c; };
const word = (w: string) => (/^[\w./:@,=+-]+$/.test(w) ? w : `'${w.replaceAll("'", "'\\''")}'`);
export const confirmLine = (c: string, words: string[]) => `npx tsx scripts/wc.ts confirmer ${c} ${words.map(word).join(' ')}`;

/** `montre` : pour une commande à confirmer, l'état actuel et ce qui va changer, sans rien écrire. */
export async function run(usage: string, options: Record<string, { type: 'string' | 'boolean' }>, mode: Mode | ((args: Args, positionals: string[]) => Mode), fn: (ctx: Ctx) => Promise<unknown>, montre?: (ctx: Ctx) => Promise<unknown>) {
  const { values, positionals } = parseArgs({ options: { env: { type: 'string', default: 'dev' }, help: { type: 'boolean' }, ...options }, allowPositionals: true });
  if (values.help) { console.log(usage); return; }
  const target = values.env;
  if (target !== 'dev' && target !== 'prod') { console.error(`--env dev|prod\n${usage}`); process.exit(2); }
  let proxy: Awaited<ReturnType<typeof connect>> | undefined;
  try {
    const how = typeof mode === 'function' ? mode(values, positionals) : mode, words = [path.basename(process.argv[1], '.ts'), ...process.argv.slice(2)];
    if (code && how !== 'confirmer') throw new OpsError('Cette commande ne se confirme pas.');
    if (how === 'confirmer' && !montre) throw new Error(`${words[0]} : rien à montrer avant de confirmer.`);
    proxy = await connect(target, { lecture: how === 'lecture' || (how === 'confirmer' && !code) });
    const ctx: Ctx = { db: getDb(proxy.env), env: proxy.env, args: values, positionals };
    const out = how === 'confirmer' ? await confirmed([words[0], { ...values }, positionals], code, () => montre!(ctx), () => fn(ctx)) : await fn(ctx);
    const next = how === 'confirmer' && !code ? { confirmer: confirmLine((out as { code: string }).code, words.map((w, i) => (words[i - 1] === '--membre' ? '<membre>' : w.replace(/^--membre=.*/s, '--membre=<membre>')))) } : {};
    if (out !== undefined) console.log(JSON.stringify(Array.isArray(out) ? out : { ...(out as object), ...next }, null, 2));
  } catch (e) {
    if (e instanceof OpsError) { console.error(`✗ ${e.message}`); process.exitCode = 1; } else throw e;
  } finally {
    await proxy?.dispose();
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
