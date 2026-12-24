// Rattrapage du Secret Coffee Club sur l'historique : essai à blanc, puis `wc.ts confirmer` pour attribuer.
// Attribution silencieuse : seen_at reste vide, le membre découvre ses stickers à sa prochaine visite. Aucune notification.
// Sortie agrégée seulement (compteurs par sticker), jamais d'identifiant de membre.
import { sql } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { evaluateSecrets, loadSecretFacts, secretEligibility } from '../../src/domain/secret-stickers';
import { secretStickers } from '../../src/db/schema';
import { SECRET_STICKERS, type SecretId } from '../../src/secret/scc/catalog';
import { run } from './_cli';

const sweep = async (db: Db, apply: boolean) => {
  const users = (await db.all<{ id: string }>(sql`select user_id as id from visits union select user_id from user_badges union select user_id from reviews union select user_id from favorite_adds`)).map((r) => r.id);
  const owned = new Set((await db.select({ u: secretStickers.userId, s: secretStickers.stickerId }).from(secretStickers)).map((r) => `${r.u}|${r.s}`));
  const perSticker: Record<string, number> = {};
  let members = 0;
  for (const id of users) {
    const fresh = apply ? await evaluateSecrets(db, id) : [...secretEligibility(await loadSecretFacts(db, id))].filter((s) => !owned.has(`${id}|${s}`));
    if (fresh.length) members++;
    for (const s of fresh) perSticker[SECRET_STICKERS[s as SecretId].name] = (perSticker[SECRET_STICKERS[s as SecretId].name] ?? 0) + 1;
  }
  return { mode: apply ? 'attribué (sans notification)' : 'essai à blanc', membresExamines: users.length, membresConcernes: members, stickers: perSticker, total: Object.values(perSticker).reduce((a, b) => a + b, 0) };
};
run('scc-backfill --env dev|prod', {}, 'confirmer', ({ db }) => sweep(db, true), ({ db }) => sweep(db, false));
