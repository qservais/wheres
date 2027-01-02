// Copies d'une photo dans R2 : `<clé>.w320.webp`, `.w480.webp`, `.w640.webp`, `.w1080.webp` (WebP q80, jamais agrandies), et l'image de partage
// (carte 1200 × 630 en JPEG : nom du café, quartier et ville, photo en portrait), dont le nom change avec le cadrage. N'écrit que ces clés.
import sharp from 'sharp';
import { and, eq, inArray } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { cafeMedia, cafes, cities } from '../../src/db/schema';
import { PHOTO_WIDTHS, ogKey, variantKey, type Photo } from '../../src/domain/cafes';
import { keepHyphens, splitCafeName } from '../../src/lib/names';
import { openCards } from '../og-card';

/** `source` : l'original d'une photo qu'on vient d'ajouter. Ses copies partent de lui, pas de la version publique déjà compressée. */
export type Row = { key: string; name: string; quartier: string | null; city: string; focal?: Photo['focal']; source?: Buffer };
type Cards = Awaited<ReturnType<typeof openCards>>;

// .rotate() : applique l'orientation EXIF (les photos de propriétaires sont des JPEG/PNG sous un nom .webp).
const SIZES = PHOTO_WIDTHS.map((w) => ({ key: (r: Row) => variantKey(r.key, w), type: 'image/webp', make: (photo: Buffer, _r: Row, _c: Cards) => sharp(photo).rotate().resize({ width: w, withoutEnlargement: true }).webp({ quality: 80 }).toBuffer() }));
// Partage : le gabarit des images du site (scripts/og-card.ts) avec le nom affiché par la fiche, « quartier · ville » et la photo.
// Rien qui vieillit (ni horaires, ni prix, ni note). Une carte par photo, pas seulement la couverture : si elle change, la suivante est prête.
const SHARE = { key: (r: Row) => ogKey(r.key, r.focal), type: 'image/jpeg', make: async (photo: Buffer, r: Row, cards: Cards) => {
  const { main, branch } = splitCafeName(r.name);
  const png = await cards.shot({ title: keepHyphens(main), branch, sub: [r.quartier, r.city].filter(Boolean).join(' · '), art: { photo, focal: r.focal } });
  // 4:4:4 : pas de bavure de couleur autour des lettres Cobalt.
  return sharp(png).jpeg({ quality: 84, chromaSubsampling: '4:4:4', mozjpeg: true }).toBuffer();
} };
export const VARIANTS = [...SIZES, SHARE];

/** Photos en ligne : toutes, ou celles de ces cafés. */
export const photosEnLigne = async (db: Db, slugs: string[] | null = null): Promise<Row[]> => (await db.select({ key: cafeMedia.r2Key, name: cafes.name, quartier: cafes.quartier, city: cities.nameFr, x: cafeMedia.focalX, y: cafeMedia.focalY }).from(cafeMedia)
  .innerJoin(cafes, eq(cafes.id, cafeMedia.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
  .where(and(eq(cafeMedia.status, 'active'), slugs ? inArray(cafes.slug, slugs) : undefined)).orderBy(cafeMedia.r2Key))
  .filter((r) => r.key.endsWith('.webp')).map(({ x, y, ...r }) => ({ ...r, ...(x === null || y === null ? {} : { focal: { x, y } }) }));

/** Fabrique ce qui manque (`force` : tout ; `partage` : seulement l'image de partage, refaite). */
export async function fabriquer(bucket: Env['MEDIA'], rows: Row[], o: { force?: boolean; partage?: boolean } = {}) {
  const cards = await openCards();
  let written = 0, skipped = 0, missing = 0, before = 0, after = 0, ogMax = 0;
  const one = async (r: Row) => {
    const todo = o.partage ? [SHARE] : o.force ? VARIANTS : (await Promise.all(VARIANTS.map(async (v) => (await bucket.head(v.key(r))) ? null : v))).filter((v) => v !== null);
    skipped += VARIANTS.length - todo.length;
    if (!todo.length) return;
    const obj = await bucket.get(r.key);
    if (!obj) { missing += 1; console.warn(`✗ original absent de R2 : ${r.key}`); return; }
    const buf = r.source ?? Buffer.from(await obj.arrayBuffer());
    before += buf.length;
    await Promise.all(todo.map(async (v) => {
      const out = await v.make(buf, r, cards);
      await bucket.put(v.key(r), out, { httpMetadata: { contentType: v.type } });
      written += 1;
      if (v === VARIANTS[0]) after += out.length;
      if (v !== SHARE) return;
      ogMax = Math.max(ogMax, out.length);
      if (out.length > 300 * 1024) console.warn(`✗ image de partage de plus de 300 Ko : ${v.key(r)}`);
    }));
  };
  // 6 photos de front : les allers-retours R2 distants dominent.
  try { for (let i = 0; i < rows.length; i += 6) await Promise.all(rows.slice(i, i + 6).map(one)); } finally { await cards.close(); }
  return { photos: rows.length, written, skipped, missing, originauxKo: Math.round(before / 1024), [`w${PHOTO_WIDTHS[0]}Ko`]: Math.round(after / 1024), ogMaxKo: Math.round(ogMax / 1024) };
}
