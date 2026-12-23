import { expect, it } from 'vitest';
import { stripGps } from '../../src/lib/strip-gps';

/** EXIF minimal : orientation 6, puis un répertoire GPS (référence « N » et latitude en trois fractions rangées à part). */
function exif(little: boolean) {
  const b = Buffer.alloc(98);
  const w16 = (v: number, i: number) => (little ? b.writeUInt16LE(v, i) : b.writeUInt16BE(v, i));
  const w32 = (v: number, i: number) => (little ? b.writeUInt32LE(v, i) : b.writeUInt32BE(v, i));
  const entry = (i: number, tag: number, type: number, count: number, value: number) => { w16(tag, i); w16(type, i + 2); w32(count, i + 4); w32(value, i + 8); };
  b.write(little ? 'II*\0' : 'MM\0*', 0, 'latin1'); w32(8, 4);
  w16(2, 8); entry(10, 0x0112, 4, 1, 6); entry(22, 0x8825, 4, 1, 38);
  w16(2, 38); entry(40, 1, 2, 2, 0x4e); entry(52, 2, 5, 3, 68);
  [50, 1, 38, 1, 47, 1].forEach((v, i) => w32(v, 68 + i * 4));
  return b;
}

it.each([true, false])('EXIF : coordonnées effacées, orientation et taille gardées (petit-boutiste : %s)', (little) => {
  const photo = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe1]), exif(little), Buffer.from('pixels')]);
  const out = stripGps(new Uint8Array(photo).buffer);
  expect(out.length).toBe(photo.length);
  expect(out.subarray(0, 4 + 38).equals(photo.subarray(0, 4 + 38))).toBe(true); // en-tête, orientation et adresse du répertoire
  expect(out.subarray(4 + 38, 4 + 92).every((x) => x === 0)).toBe(true); // répertoire et latitude
  expect(out.subarray(-6).toString()).toBe('pixels');
});

it('XMP : attributs et balises effacés, le reste intact', () => {
  const xmp = '<rdf exif:GPSLatitude="50,38.4N" tiff:Make="Apple"><exif:GPSLongitude>5,34.3E</exif:GPSLongitude><dc:title>Café</dc:title></rdf>';
  const out = stripGps(new Uint8Array(Buffer.from(xmp)).buffer).toString();
  expect(out).not.toMatch(/50,38|5,34/);
  expect(out).toContain('tiff:Make="Apple"');
  expect(out).toContain('<dc:title>Café</dc:title>');
});

it('fichier tronqué ou adresses hors du fichier : jamais d’erreur', () => {
  const whole = exif(true);
  for (let n = 0; n <= whole.length; n++) expect(stripGps(new Uint8Array(whole.subarray(0, n)).buffer).length).toBe(n);
  const wild = exif(false); wild.writeUInt32BE(0xffffffff, 4);
  expect(() => stripGps(new Uint8Array(wild).buffer)).not.toThrow();
});
