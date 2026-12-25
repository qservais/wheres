// Préparation d'une photo sur le Mac. Dans Node et non dans vitest : la suite tourne dans l'environnement du Worker, qui ne sait pas lire une image.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { after, test } from 'node:test';
import sharp from 'sharp';
import { preparer } from '../../scripts/photos/preparer';

const dir = mkdtempSync(path.join(tmpdir(), 'wc-test-')), at = (n: string) => path.join(dir, n);
after(() => rmSync(dir, { recursive: true, force: true }));
const image = (width: number, height: number) => sharp({ create: { width, height, channels: 3, background: '#c33' } });
const GPS = { IFD0: { Make: 'Apple' }, IFD3: { GPSLatitudeRef: 'N', GPSLatitude: '50/1 38/1 47/1', GPSLongitudeRef: 'E', GPSLongitude: '5/1 34/1 11/1' } };
/** Latitude telle que l'EXIF la range : trois fractions, dans un sens ou dans l'autre. */
const position = (b: Buffer) => [true, false].some((le) => { const x = Buffer.alloc(24); [50, 1, 38, 1, 47, 1].forEach((v, i) => (le ? x.writeUInt32LE(v, i * 4) : x.writeUInt32BE(v, i * 4))); return b.includes(x); });

test('photo de téléphone : position effacée des deux versions, image redressée, 2400 px au plus', async () => {
  await image(3000, 1500).withExif(GPS).withMetadata({ orientation: 6 }).withExifMerge(GPS).jpeg().toFile(at('tel.jpg'));
  assert.ok(position(await sharp(at('tel.jpg')).metadata().then((m) => m.exif!)), 'le fichier de départ doit porter une position');
  const p = await preparer(at('tel.jpg')), pub = await sharp(p.publique).metadata();
  assert.equal(position(Buffer.from(p.original)), false);
  assert.equal((await sharp(p.original).metadata()).orientation, 6);
  assert.deepEqual([pub.format, pub.width, pub.height, pub.exif, pub.xmp], ['webp', 1200, 2400, undefined, undefined]);
  assert.deepEqual([p.type, p.largeur, p.hauteur], ['image/jpeg', 1200, 2400]);
});

test('petite photo jamais agrandie ; même fichier, même empreinte', async () => {
  await image(500, 400).png().toFile(at('petite.png'));
  const [a, b] = [await preparer(at('petite.png')), await preparer(at('petite.png'))];
  assert.deepEqual([a.type, a.largeur, a.hauteur], ['image/png', 500, 400]);
  assert.equal(a.hash, b.hash);
});

test('fichier absent, texte ou format refusé : un message clair', async () => {
  await assert.rejects(preparer(at('rien.jpg')), /Fichier introuvable/);
  writeFileSync(at('texte.jpg'), 'pas une photo');
  await assert.rejects(preparer(at('texte.jpg')), /pas une photo lisible/);
  await image(10, 10).gif().toFile(at('anim.gif'));
  await assert.rejects(preparer(at('anim.gif')), /pas une photo lisible/);
});

test('HEIC d’iPhone lu par macOS', { skip: process.platform !== 'darwin' && 'macOS seulement' }, async () => {
  await image(800, 600).jpeg().toFile(at('a.jpg'));
  execFileSync('sips', ['-s', 'format', 'heic', at('a.jpg'), '--out', at('a.heic')], { stdio: 'pipe' });
  const p = await preparer(at('a.heic'));
  assert.deepEqual([p.type, p.largeur, p.hauteur], ['image/jpeg', 800, 600]);
});
