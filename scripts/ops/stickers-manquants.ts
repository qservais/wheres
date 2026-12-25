// Stickers dont la règle est déjà remplie, mais pas encore au passeport : essai à blanc, puis `wc.ts confirmer` pour attribuer.
import { attribuer, manquants } from '../../src/domain/ops/progression';
import { run } from './_cli';

run('stickers-manquants [--membre <identifiant ou e-mail>] --env dev|prod', { membre: { type: 'string' } }, 'confirmer', ({ db, args }) => attribuer(db, args.membre as string | undefined), async ({ db, args }) => (await manquants(db, args.membre as string | undefined)).bilan);
