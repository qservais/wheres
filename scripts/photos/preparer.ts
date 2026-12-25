// Un fichier donné par Quentin → l'original sans position GPS et la version publique (WebP q90, redressée, 2400 px au plus). Mac seulement.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import sharp from 'sharp';
import { OpsError } from '../../src/domain/cafe-ops';
import { stripGps } from '../../src/lib/strip-gps';

const TYPES: Record<string, string> = { jpeg: 'image/jpeg', png: 'image/png', webp: 'image/webp' };

/** iPhone : `sharp` ne lit pas le HEIC, macOS si. */
function fromHeic(file: string): Buffer {
  const dir = mkdtempSync(path.join(tmpdir(), 'wc-photo-'));
  try {
    const out = path.join(dir, 'photo.jpg');
    execFileSync('sips', ['-s', 'format', 'jpeg', '-s', 'formatOptions', 'best', file, '--out', out], { stdio: 'pipe' });
    return readFileSync(out);
  } catch { throw new OpsError('Photo HEIC illisible : exporte-la en JPEG.'); } finally { rmSync(dir, { recursive: true, force: true }); }
}

export async function preparer(file: string) {
  let raw: Buffer;
  try { raw = readFileSync(file); } catch { throw new OpsError(`Fichier introuvable : ${file}`); }
  const hash = createHash('sha256').update(raw).digest('hex');
  if (/^(heic|heix|hevc|mif1|msf1)$/.test(raw.toString('latin1', 8, 12))) raw = fromHeic(path.resolve(file));
  const original = stripGps(new Uint8Array(raw).buffer);
  const meta = await sharp(original).metadata().catch(() => null), type = meta && TYPES[meta.format];
  if (!meta || !type) throw new OpsError('Ce fichier n’est pas une photo lisible (JPEG, PNG, WebP ou HEIC).');
  // sharp n'écrit aucune métadonnée si on ne le demande pas : ni position, ni appareil.
  const { data: publique, info } = await sharp(original).rotate().resize({ width: 2400, height: 2400, fit: 'inside', withoutEnlargement: true }).webp({ quality: 90 }).toBuffer({ resolveWithObject: true });
  return { hash, original, type, publique, largeur: info.width, hauteur: info.height };
}
