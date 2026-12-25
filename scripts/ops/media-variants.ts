// Variantes des photos de cafés dans R2 : `<clé>.w320.webp`, `.w480.webp`, `.w640.webp`, `.w1080.webp` (WebP q80, jamais agrandies)
// et `<clé>.og.jpg`, l'image de partage de la fiche (carte 1200 × 630 en JPEG : nom du café, quartier et ville, photo en portrait).
// N'écrit QUE ces clés dans R2 ; ne touche ni aux originaux ni à D1 (lecture seule). Idempotent : une variante déjà présente est sautée.
import sharp from 'sharp';
import { and, eq, inArray } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { cafeMedia, cafes, cities } from '../../src/db/schema';
import { PHOTO_WIDTHS, ogKey, variantKey } from '../../src/domain/cafes';
import { keepHyphens, splitCafeName } from '../../src/lib/names';
import { openCards } from '../og-card';
import { run } from './_cli';
import { OpsError } from './ops';

type Row = { key: string; name: string; quartier: string | null; city: string };
let cards: Awaited<ReturnType<typeof openCards>>;

// .rotate() : applique l'orientation EXIF (les photos de propriétaires sont des JPEG/PNG sous un nom .webp).
const VARIANTS: { key: (k: string) => string; type: string; make: (photo: Buffer, r: Row) => Promise<Buffer> }[] = [
  ...PHOTO_WIDTHS.map((w) => ({ key: (k: string) => variantKey(k, w), type: 'image/webp', make: (photo: Buffer) => sharp(photo).rotate().resize({ width: w, withoutEnlargement: true }).webp({ quality: 80 }).toBuffer() })),
  // Partage : le gabarit des images du site (scripts/og-card.ts) avec le nom affiché par la fiche, « quartier · ville » et la photo.
  // Rien qui vieillit (ni horaires, ni prix, ni note). Une carte par photo, pas seulement la couverture : si elle change, la suivante est prête.
  { key: ogKey, type: 'image/jpeg', make: async (photo, r) => {
    const { main, branch } = splitCafeName(r.name);
    const png = await cards.shot({ title: keepHyphens(main), branch, sub: [r.quartier, r.city].filter(Boolean).join(' · '), art: { photo } });
    // 4:4:4 : pas de bavure de couleur autour des lettres Cobalt.
    return sharp(png).jpeg({ quality: 84, chromaSubsampling: '4:4:4', mozjpeg: true }).toBuffer();
  } },
];

const photos = (db: Db, og: string[] | null = null): Promise<Row[]> => db.select({ key: cafeMedia.r2Key, name: cafes.name, quartier: cafes.quartier, city: cities.nameFr }).from(cafeMedia)
  .innerJoin(cafes, eq(cafes.id, cafeMedia.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
  .where(and(eq(cafeMedia.status, 'active'), og ? inArray(cafes.slug, og) : undefined)).orderBy(cafeMedia.r2Key).then((rows) => rows.filter((r) => r.key.endsWith('.webp')));

await run(
  'npx tsx scripts/ops/media-variants.ts --env dev|prod [--force] [--og <slug>,<slug>] [--delete]\n  --force : régénère les variantes existantes · --og : refait seulement l’image de partage de ces cafés (nom ou quartier changé) · --delete : supprime toutes les variantes, après `wc.ts confirmer` (retour arrière : /media/ ressert les originaux)',
  { force: { type: 'boolean' }, og: { type: 'string' }, delete: { type: 'boolean' } },
  // Des copies refaites à volonté, rien d'éditorial ; les supprimer toutes alourdit tout le site d'un coup.
  (args) => (args.delete ? 'confirmer' : 'courante'),
  async ({ db, env, args }) => {
    const og = typeof args.og === 'string' ? args.og.split(',').map((s) => s.trim()).filter(Boolean) : null;
    if (og && (!og.length || args.delete)) throw new OpsError('--og attend des slugs, sans --delete');
    const rows = await photos(db, og), keys = rows.map((r) => r.key);
    if (args.delete) {
      for (const k of keys) await env.MEDIA.delete(VARIANTS.map((v) => v.key(k)));
      return { deleted: keys.length * VARIANTS.length };
    }
    cards = await openCards();
    let written = 0, skipped = 0, missing = 0, before = 0, after = 0, ogMax = 0;
    const one = async (r: Row) => {
      const k = r.key;
      const todo = og ? VARIANTS.filter((v) => v.key === ogKey) : args.force ? VARIANTS : (await Promise.all(VARIANTS.map(async (v) => (await env.MEDIA.head(v.key(k))) ? null : v))).filter((v) => v !== null);
      skipped += VARIANTS.length - todo.length;
      if (!todo.length) return;
      const obj = await env.MEDIA.get(k);
      if (!obj) { missing += 1; console.warn(`✗ original absent de R2 : ${k}`); return; }
      const buf = Buffer.from(await obj.arrayBuffer());
      before += buf.length;
      await Promise.all(todo.map(async (v) => {
        const out = await v.make(buf, r);
        await env.MEDIA.put(v.key(k), out, { httpMetadata: { contentType: v.type } });
        written += 1;
        if (v === VARIANTS[0]) after += out.length;
        if (v.key !== ogKey) return;
        ogMax = Math.max(ogMax, out.length);
        if (out.length > 300 * 1024) console.warn(`✗ image de partage de plus de 300 Ko : ${v.key(k)}`);
      }));
    };
    // 6 photos de front : les allers-retours R2 distants dominent.
    try { for (let i = 0; i < rows.length; i += 6) await Promise.all(rows.slice(i, i + 6).map(one)); } finally { await cards.close(); }
    return { photos: keys.length, written, skipped, missing, originauxKo: Math.round(before / 1024), [`w${PHOTO_WIDTHS[0]}Ko`]: Math.round(after / 1024), ogMaxKo: Math.round(ogMax / 1024) };
  },
  async ({ db, args }) => {
    if (args.og !== undefined || args.force) throw new OpsError('--delete se lance seul : il supprime toutes les variantes.');
    const keys = (await photos(db)).map((r) => r.key);
    return { supprime: 'toutes les variantes et images de partage des photos en ligne', photos: keys.length, fichiers: keys.length * VARIANTS.length, originaux: 'gardés', cles: keys };
  },
);
