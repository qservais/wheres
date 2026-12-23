// La position inscrite dans une photo ne doit jamais arriver sur nos serveurs. L'appareil la retire déjà en réduisant la photo ;
// ici, le filet : l'original part parfois tel quel (HEIC illisible par le navigateur, formulaire sans JS).
import { Buffer } from 'node:buffer';

const TIFF = [Buffer.from('II*\0', 'latin1'), Buffer.from('MM\0*', 'latin1')];
const XMP = Buffer.from('exif:GPS', 'latin1');
const SIZES = [0, 1, 1, 2, 4, 8, 1, 1, 2, 4, 8, 4, 8]; // octets par type TIFF

/**
 * Efface sur place les coordonnées GPS (EXIF et XMP) d'un JPEG, PNG, WebP ou HEIC. La taille du fichier ne change pas : ni l'image,
 * ni l'orientation (sauf d'un PNG, dont la somme de contrôle EXIF ne tombe plus juste), ni les tables du conteneur ne bougent :
 * le même code vaut pour les quatre formats.
 * shortcut: un XMP compressé dans un PNG n'est pas lu, à revoir si un appareil photo en produit.
 */
export function stripGps(file: ArrayBuffer): Buffer {
  const b = Buffer.from(file);
  TIFF.forEach((magic, big) => {
    // Un fichier normal a un ou deux en-têtes ; la borne évite qu'un fichier piégé occupe le serveur.
    for (let at = b.indexOf(magic), n = 0; at !== -1 && n < 32; at = b.indexOf(magic, at + 4), n++) wipeExif(b, at, !big);
  });
  for (let at = b.indexOf(XMP); at !== -1; at = b.indexOf(XMP, at + XMP.length)) wipeXmp(b, at + XMP.length);
  return b;
}

/** `start` : en-tête TIFF, d'où partent toutes les adresses. Vide le répertoire que désigne l'étiquette 0x8825 (GPS). */
function wipeExif(b: Buffer, start: number, little: boolean) {
  const end = b.length;
  const u16 = (i: number) => (i + 2 > end ? 0 : little ? b.readUInt16LE(i) : b.readUInt16BE(i));
  const u32 = (i: number) => (i + 4 > end ? end : little ? b.readUInt32LE(i) : b.readUInt32BE(i));
  const entries = (dir: number) => Array.from({ length: Math.min(u16(dir), 512) }, (_, i) => dir + 2 + i * 12).filter((e) => e + 12 <= end);
  for (const e of entries(start + u32(start + 4))) {
    if (u16(e) !== 0x8825) continue;
    const gps = start + u32(e + 8);
    for (const g of entries(gps)) {
      const size = (SIZES[u16(g + 2)] ?? 0) * u32(g + 4), at = start + u32(g + 8);
      if (size > 4 && at < end) b.fill(0, at, Math.min(at + size, end));
      b.fill(0, g, g + 12);
    }
    if (gps + 2 <= end) b.fill(0, gps, gps + 2); // répertoire vide
  }
}

/** Valeur d'attribut (`="…"`) ou de balise (`>…<`) qui suit le nom de l'étiquette. */
function wipeXmp(b: Buffer, from: number) {
  const max = Math.min(from + 400, b.length);
  let i = from;
  while (i < max && b[i] !== 0x22 && b[i] !== 0x27 && b[i] !== 0x3e) i++;
  for (i++; i < max && b[i] !== 0x22 && b[i] !== 0x27 && b[i] !== 0x3c; i++) b[i] = 0x20;
}
