// Rattrapage du Secret Coffee Club sur l'historique : essai à blanc par défaut, `--apply` pour attribuer.
// Attribution silencieuse : seen_at reste vide, le membre découvre ses stickers à sa prochaine visite. Aucune notification.
// Sortie agrégée seulement (compteurs par sticker), jamais d'identifiant de membre.
import { sql } from 'drizzle-orm';
import { evaluateSecrets, loadSecretFacts, secretEligibility } from '../../src/domain/secret-stickers';
import { secretStickers } from '../../src/db/schema';
import { SECRET_STICKERS, type SecretId } from '../../src/secret/scc/catalog';
import { run } from './_cli';

run('scc-backfill --env dev|prod [--apply]', { apply: { type: 'boolean' } }, async ({ db, args }) => {
  const users = (await db.all<{ id: string }>(sql`select user_id as id from visits union select user_id from user_badges union select user_id from reviews union select user_id from favorite_adds`)).map((r) => r.id);
  const owned = new Set((await db.select({ u: secretStickers.userId, s: secretStickers.stickerId }).from(secretStickers)).map((r) => `${r.u}|${r.s}`));
  const perSticker: Record<string, number> = {};
  let members = 0;
  for (const id of users) {
    const fresh = args.apply ? await evaluateSecrets(db, id) : [...secretEligibility(await loadSecretFacts(db, id))].filter((s) => !owned.has(`${id}|${s}`));
    if (fresh.length) members++;
    for (const s of fresh) perSticker[SECRET_STICKERS[s as SecretId].name] = (perSticker[SECRET_STICKERS[s as SecretId].name] ?? 0) + 1;
  }
  return { mode: args.apply ? 'attribué (sans notification)' : 'essai à blanc', membresExamines: users.length, membresConcernes: members, stickers: perSticker, total: Object.values(perSticker).reduce((a, b) => a + b, 0) };
}, (args) => !args.apply);
