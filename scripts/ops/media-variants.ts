// Variantes redimensionnées des photos de cafés dans R2 : `<clé>.w320.webp`, `.w480.webp`, `.w640.webp`, `.w1080.webp` (WebP q80, jamais agrandies).
// N'écrit QUE ces clés dans R2 ; ne touche ni aux originaux ni à D1 (lecture seule). Idempotent : une variante déjà présente est sautée.
import sharp from 'sharp';
import { eq } from 'drizzle-orm';
import { cafeMedia } from '../../src/db/schema';
import { PHOTO_WIDTHS, variantKey } from '../../src/domain/cafes';
import { run } from './_cli';

await run(
  'npx tsx scripts/ops/media-variants.ts --env dev|prod [--force] [--delete]\n  --force : régénère les variantes existantes · --delete : supprime les variantes (retour arrière : /media/ ressert les originaux)',
  { force: { type: 'boolean' }, delete: { type: 'boolean' } },
  async ({ db, env, args }) => {
    const rows = await db.select({ key: cafeMedia.r2Key }).from(cafeMedia).where(eq(cafeMedia.status, 'active'));
    const keys = rows.map((r) => r.key).filter((k) => k.endsWith('.webp'));
    if (args.delete) {
      for (const k of keys) await env.MEDIA.delete(PHOTO_WIDTHS.map((w) => variantKey(k, w)));
      return { deleted: keys.length * PHOTO_WIDTHS.length };
    }
    let written = 0, skipped = 0, missing = 0, before = 0, after = 0;
    const one = async (k: string) => {
      const todo = args.force ? [...PHOTO_WIDTHS] : (await Promise.all(PHOTO_WIDTHS.map(async (w) => (await env.MEDIA.head(variantKey(k, w))) ? null : w))).filter((w) => w !== null);
      skipped += PHOTO_WIDTHS.length - todo.length;
      if (!todo.length) return;
      const obj = await env.MEDIA.get(k);
      if (!obj) { missing += 1; console.warn(`✗ original absent de R2 : ${k}`); return; }
      const buf = Buffer.from(await obj.arrayBuffer());
      before += buf.length;
      await Promise.all(todo.map(async (w) => {
        // .rotate() : applique l'orientation EXIF (les photos de propriétaires sont des JPEG/PNG sous un nom .webp).
        const out = await sharp(buf).rotate().resize({ width: w, withoutEnlargement: true }).webp({ quality: 80 }).toBuffer();
        await env.MEDIA.put(variantKey(k, w), out, { httpMetadata: { contentType: 'image/webp' } });
        written += 1;
        if (w === PHOTO_WIDTHS[0]) after += out.length;
      }));
    };
    // 6 photos de front : les allers-retours R2 distants dominent.
    for (let i = 0; i < keys.length; i += 6) await Promise.all(keys.slice(i, i + 6).map(one));
    return { photos: keys.length, written, skipped, missing, originauxKo: Math.round(before / 1024), [`w${PHOTO_WIDTHS[0]}Ko`]: Math.round(after / 1024) };
  },
);
