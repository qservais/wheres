// Les fichiers d'une opération photo, autour de l'écriture en base (src/domain/ops/photos.ts). Avant : un fichier sans ligne en base n'est jamais servi,
// donc une coupure ne montre rien et relancer reprend. Après, pour un effacement : la ligne dit déjà que la photo ne peut plus revenir.
import { and, eq, isNotNull } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { cafeMedia, cafes, cities, contributions } from '../../src/db/schema';
import { deletePhoto, OpsError, originalKey, resolveCafe } from '../../src/domain/cafe-ops';
import type { Args, Outcome } from '../../src/domain/ops/engine';
import { fabriquer } from './variantes';
import { preparer } from './preparer';

type Bucket = Env['MEDIA'];
const cle = (db: Db, id: string) => db.select({ key: cafeMedia.r2Key, slug: cafes.slug, name: cafes.name, quartier: cafes.quartier, city: cities.nameFr }).from(cafeMedia).innerJoin(cafes, eq(cafes.id, cafeMedia.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId)).where(eq(cafeMedia.id, id)).get();

/** Lit le fichier local et ajoute son empreinte à la demande. */
export async function lire(name: string, args: Args) {
  if (args.empreinte !== undefined) throw new OpsError('--empreinte se calcule toute seule.');
  if (name !== 'photo ajouter') return null;
  if (!args.fichier) throw new OpsError('--fichier est requis.');
  const p = await preparer(args.fichier);
  args.empreinte = p.hash;
  return { ...p, note: `${p.largeur} × ${p.hauteur} px, ${Math.round(p.publique.length / 1024)} Ko${Math.min(p.largeur, p.hauteur) < 640 ? '. Petite : elle sera floue en grand.' : ''}` };
}

export async function avant(db: Db, bucket: Bucket, name: string, args: Args, out: Outcome, file: Awaited<ReturnType<typeof lire>>) {
  if (name === 'photo ajouter') {
    const cafe = await resolveCafe(db, args.cafe!), key = `cafes/${cafe.id}/${args.empreinte!.slice(0, 24)}.webp`, city = (await db.select({ name: cities.nameFr }).from(cities).where(eq(cities.id, cafe.cityId)).get())!.name;
    // Déjà en base : ne renvoie que ce qui manque.
    if (!out.inchange || !await bucket.head(originalKey(key))) await bucket.put(originalKey(key), file!.original, { httpMetadata: { contentType: file!.type } });
    if (!out.inchange || !await bucket.head(key)) await bucket.put(key, file!.publique, { httpMetadata: { contentType: 'image/webp' } });
    const now = await db.select({ x: cafeMedia.focalX, y: cafeMedia.focalY }).from(cafeMedia).where(eq(cafeMedia.r2Key, key)).get();
    await complet(fabriquer(bucket, [{ key, name: cafe.name, quartier: cafe.quartier, city, source: file!.original, ...(now?.x == null || now.y == null ? {} : { focal: { x: now.x, y: now.y } }) }]));
    return;
  }
  if (out.inchange) return;
  // Rétablir ou annuler : une photo ne redevient visible que si son fichier est là.
  for (const p of out.apres) if (p.table === 'cafe_media' && p.row?.status === 'active') {
    const key = p.row.r2_key ?? (await cle(db, String(p.key.id)))?.key;
    if (!key || !await bucket.head(String(key))) throw new OpsError('Ses fichiers ne sont plus dans le stockage : importe-la de nouveau.');
  }
  if (name === 'photo cadrer') {
    const m = (await cle(db, args.photo!))!, { focal_x: x, focal_y: y } = { ...out.avant[0].row, ...out.apres[0].row } as { focal_x?: number; focal_y?: number };
    const now = await db.select({ x: cafeMedia.focalX, y: cafeMedia.focalY }).from(cafeMedia).where(eq(cafeMedia.id, args.photo!)).get();
    await complet(fabriquer(bucket, [{ ...m, focal: { x: x ?? now!.x!, y: y ?? now!.y! } }], { partage: true }));
  }
}
async function complet(done: ReturnType<typeof fabriquer>) { if ((await done).missing) throw new OpsError('Fichier absent du stockage. Rien n’a été écrit.'); }

export async function apres(db: Db, bucket: Bucket, name: string, args: Args) {
  if (name !== 'photo effacer') return;
  await deletePhoto(bucket, (await cle(db, args.photo!))!.key);
  // La photo d'un membre a aussi sa copie privée, jointe à sa proposition.
  for (const c of await db.select({ id: contributions.id, key: contributions.photoKey }).from(contributions).where(and(eq(contributions.mediaId, args.photo!), isNotNull(contributions.photoKey)))) {
    await bucket.delete(c.key!);
    await db.update(contributions).set({ photoKey: null }).where(eq(contributions.id, c.id));
  }
}
