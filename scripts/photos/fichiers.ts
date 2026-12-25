// Les fichiers d'une opération photo, autour de l'écriture en base (src/domain/ops/photos.ts). Avant : un fichier sans ligne en base n'est jamais servi,
// donc une coupure ne montre rien et relancer reprend. Après, pour un effacement : la ligne dit déjà que la photo ne peut plus revenir.
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { cafeMedia, cafes, cities } from '../../src/db/schema';
import { deletePhoto, OpsError, originalKey } from '../../src/domain/cafe-ops';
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
  if (out.inchange) return;
  if (name === 'photo ajouter') {
    const row = out.apres[0].row!, key = String(row.r2_key), cafe = (await db.select({ name: cafes.name, quartier: cafes.quartier, city: cities.nameFr }).from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).where(eq(cafes.id, String(row.cafe_id))).get())!;
    await bucket.put(originalKey(key), file!.original, { httpMetadata: { contentType: file!.type } });
    await bucket.put(key, file!.publique, { httpMetadata: { contentType: 'image/webp' } });
    await complet(fabriquer(bucket, [{ key, ...cafe }]));
  } else if (name === 'photo cadrer') {
    const m = (await cle(db, args.photo!))!, { focal_x: x, focal_y: y } = { ...out.avant[0].row, ...out.apres[0].row } as { focal_x?: number; focal_y?: number };
    const now = await db.select({ x: cafeMedia.focalX, y: cafeMedia.focalY }).from(cafeMedia).where(eq(cafeMedia.id, args.photo!)).get();
    await complet(fabriquer(bucket, [{ ...m, focal: { x: x ?? now!.x!, y: y ?? now!.y! } }], { partage: true }));
  } else if (name === 'photo retablir' && !(await bucket.head((await cle(db, args.photo!))!.key))) throw new OpsError('Ses fichiers ne sont plus dans le stockage : importe-la de nouveau.');
}
async function complet(done: ReturnType<typeof fabriquer>) { if ((await done).missing) throw new OpsError('Fichier absent du stockage. Rien n’a été écrit.'); }

export async function apres(db: Db, bucket: Bucket, name: string, args: Args) {
  if (name !== 'photo effacer') return;
  await deletePhoto(bucket, (await cle(db, args.photo!))!.key);
}

/** L'écriture a échoué après l'envoi : ne laisse pas d'original sans photo. */
export async function rate(db: Db, bucket: Bucket, name: string, out: Outcome) {
  if (name === 'photo ajouter' && !out.inchange && !(await cle(db, String(out.apres[0].key.id)))) await deletePhoto(bucket, String(out.apres[0].row!.r2_key));
}
