// Rattrapage des copies de photos (scripts/photos/variantes.ts). Ne touche ni aux photos elles-mêmes ni à la base. Une copie déjà présente est sautée.
import { fabriquer, photosEnLigne, VARIANTS } from '../photos/variantes';
import { run } from './_cli';
import { OpsError } from './ops';

await run(
  'npx tsx scripts/ops/media-variants.ts --env dev|prod [--force] [--og <slug>,<slug>] [--delete]\n  --force : régénère les variantes existantes · --og : refait seulement l’image de partage de ces cafés (nom ou quartier changé) · --delete : supprime toutes les variantes, après `wc.ts confirmer` (retour arrière : /media/ ressert les originaux)',
  { force: { type: 'boolean' }, og: { type: 'string' }, delete: { type: 'boolean' } },
  // Des copies refaites à volonté, rien d'éditorial ; les supprimer toutes alourdit tout le site d'un coup.
  (args) => (args.delete ? 'confirmer' : 'courante'),
  async ({ db, env, args }) => {
    const og = typeof args.og === 'string' ? args.og.split(',').map((s) => s.trim()).filter(Boolean) : null;
    if (og && (!og.length || args.delete)) throw new OpsError('--og attend des slugs, sans --delete');
    const rows = await photosEnLigne(db, og);
    if (!args.delete) return fabriquer(env.MEDIA, rows, { force: args.force === true, partage: !!og });
    for (const r of rows) await env.MEDIA.delete(VARIANTS.map((v) => v.key(r)));
    return { deleted: rows.length * VARIANTS.length };
  },
  async ({ db, args }) => {
    if (args.og !== undefined || args.force) throw new OpsError('--delete se lance seul : il supprime toutes les variantes.');
    const cles = (await photosEnLigne(db)).map((r) => r.key);
    return { supprime: 'toutes les variantes et images de partage des photos en ligne', photos: cles.length, fichiers: cles.length * VARIANTS.length, originaux: 'gardés', cles };
  },
);
