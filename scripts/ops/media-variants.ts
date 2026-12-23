// Variantes des photos de cafés dans R2 : `<clé>.w320.webp`, `.w480.webp`, `.w640.webp`, `.w1080.webp` (WebP q80, jamais agrandies)
// et `<clé>.og.jpg`, l'image de partage de la fiche (paysage 1200 × 630 cadré sur le centre, JPEG).
// N'écrit QUE ces clés dans R2 ; ne touche ni aux originaux ni à D1 (lecture seule). Idempotent : une variante déjà présente est sautée.
import sharp, { type Sharp } from 'sharp';
import { eq } from 'drizzle-orm';
import { cafeMedia } from '../../src/db/schema';
import { OG_SIZE, PHOTO_WIDTHS, ogKey, variantKey } from '../../src/domain/cafes';
import { run } from './_cli';

// Toutes les photos ont leur variante de partage, pas seulement la couverture : si la couverture change, la suivante est prête.
const VARIANTS: { key: (k: string) => string; type: string; make: (img: Sharp) => Sharp }[] = [
  ...PHOTO_WIDTHS.map((w) => ({ key: (k: string) => variantKey(k, w), type: 'image/webp', make: (img: Sharp) => img.resize({ width: w, withoutEnlargement: true }).webp({ quality: 80 }) })),
  { key: ogKey, type: 'image/jpeg', make: (img) => img.resize({ ...OG_SIZE, fit: 'cover' }).jpeg({ quality: 78, mozjpeg: true }) },
];

await run(
  'npx tsx scripts/ops/media-variants.ts --env dev|prod [--force] [--delete]\n  --force : régénère les variantes existantes · --delete : supprime les variantes (retour arrière : /media/ ressert les originaux)',
  { force: { type: 'boolean' }, delete: { type: 'boolean' } },
  async ({ db, env, args }) => {
    const rows = await db.select({ key: cafeMedia.r2Key }).from(cafeMedia).where(eq(cafeMedia.status, 'active'));
    const keys = rows.map((r) => r.key).filter((k) => k.endsWith('.webp'));
    if (args.delete) {
      for (const k of keys) await env.MEDIA.delete(VARIANTS.map((v) => v.key(k)));
      return { deleted: keys.length * VARIANTS.length };
    }
    let written = 0, skipped = 0, missing = 0, before = 0, after = 0, ogMax = 0;
    const one = async (k: string) => {
      const todo = args.force ? VARIANTS : (await Promise.all(VARIANTS.map(async (v) => (await env.MEDIA.head(v.key(k))) ? null : v))).filter((v) => v !== null);
      skipped += VARIANTS.length - todo.length;
      if (!todo.length) return;
      const obj = await env.MEDIA.get(k);
      if (!obj) { missing += 1; console.warn(`✗ original absent de R2 : ${k}`); return; }
      const buf = Buffer.from(await obj.arrayBuffer());
      before += buf.length;
      await Promise.all(todo.map(async (v) => {
        // .rotate() : applique l'orientation EXIF (les photos de propriétaires sont des JPEG/PNG sous un nom .webp).
        const out = await v.make(sharp(buf).rotate()).toBuffer();
        await env.MEDIA.put(v.key(k), out, { httpMetadata: { contentType: v.type } });
        written += 1;
        if (v === VARIANTS[0]) after += out.length;
        if (v.key === ogKey) ogMax = Math.max(ogMax, out.length);
        if (out.length > 300 * 1024) console.warn(`✗ plus de 300 Ko : ${v.key(k)}`);
      }));
    };
    // 6 photos de front : les allers-retours R2 distants dominent.
    for (let i = 0; i < keys.length; i += 6) await Promise.all(keys.slice(i, i + 6).map(one));
    return { photos: keys.length, written, skipped, missing, originauxKo: Math.round(before / 1024), [`w${PHOTO_WIDTHS[0]}Ko`]: Math.round(after / 1024), ogMaxKo: Math.round(ogMax / 1024) };
  },
);
