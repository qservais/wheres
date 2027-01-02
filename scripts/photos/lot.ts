// Réception d'un lot de photos validées, envoyé chiffré par ChatGPT sur GitHub (docs/photos.md) : rassemble, déchiffre, contrôle et range dans un
// dossier privé du Mac. Ne publie rien : la suite passe par `scripts/wc.ts photo …`. Relancer ne refait rien si le lot est déjà là.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, lstatSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { Decrypter } from 'age-encryption';
import sharp from 'sharp';

const PRIVE = path.join(homedir(), '.wheres-coffee');
const sha = (b: Uint8Array) => createHash('sha256').update(b).digest('hex');
class LotError extends Error {}
const non = (m: string): never => { throw new LotError(m); };

const json = (b: Buffer, nom: string): unknown => { try { return JSON.parse(b.toString('utf8')); } catch { return non(`${nom} est illisible.`); } };

interface Fiche { lot: string; sha256: string; octets: number; morceaux: { nom: string; sha256: string }[] }
export interface PhotoLot { numero: string; fichier: string; sha256: string; cafe: string; adresse: string; statut: string; sujet: string; description: string; focal?: { x: number; y: number } | null; couverture?: string }

/** Le ZIP en clair, vérifié morceau par morceau puis en entier. `lire` rend un fichier du dépôt chiffré. */
export async function dechiffrer(lot: string, lire: (nom: string) => Buffer, cle: string): Promise<Buffer> {
  const f = json(lire('lot.json'), 'lot.json') as Fiche;
  if (f.lot !== lot) non(`lot.json annonce « ${f.lot} », pas « ${lot} ».`);
  if (!Array.isArray(f.morceaux) || !f.morceaux.length || f.morceaux.some((m, i) => m.nom !== `lot.zip.age.${String(i + 1).padStart(3, '0')}`)) non('lot.json : morceaux absents ou mal numérotés.');
  const parts = f.morceaux.map((m) => { const b = lire(m.nom); if (sha(b) !== m.sha256) non(`${m.nom} est abîmé ou incomplet : à renvoyer, lui seul.`); return b; });
  const d = new Decrypter();
  d.addIdentity(cle);
  const zip = Buffer.from(await d.decrypt(Buffer.concat(parts)).catch(() => non('Déchiffrement refusé : le lot n’est pas chiffré pour la clé de ce Mac.')));
  if (sha(zip) !== f.sha256 || zip.length !== f.octets) non('Le ZIP déchiffré ne correspond pas à l’empreinte annoncée.');
  return zip;
}

const unzip = (...a: string[]) => { try { return execFileSync('unzip', a, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }); } catch { return non('ZIP vide ou illisible.'); } };

/** Noms simples seulement : ni chemin qui sort du dossier, ni fichier caché, ni archive piégée. */
export function extraire(zip: Buffer, dossier: string) {
  if (zip.length > 1e9) non('ZIP de plus de 1 Go : à couper en plusieurs lots.');
  const fichier = path.join(dossier, 'lot.zip');
  writeFileSync(fichier, zip);
  const noms = unzip('-Z1', fichier).split('\n').filter(Boolean);
  const mauvais = noms.find((n) => n.startsWith('/') || n.split('/').some((s) => s.startsWith('.')) || !/^[\p{L}\p{M}\p{N} _().,'’/-]+$/u.test(n));
  if (mauvais) non(`Nom de fichier refusé dans le ZIP : ${JSON.stringify(mauvais)}`);
  const poids = Number(unzip('-Zt', fichier).match(/(\d+) bytes uncompressed/)?.[1]);
  if (!(poids <= 2e9) || noms.length > 500) non('ZIP trop lourd, ou illisible.');
  unzip('-q', '-o', fichier, '-d', path.join(dossier, 'contenu'));
  rmSync(fichier);
}

/** Ce que contient le lot, et tout ce qui empêche de le publier tel quel. */
export async function controler(lot: string, contenu: string) {
  const problemes: string[] = [], fichiers = readdirSync(contenu, { recursive: true, encoding: 'utf8' }).filter((f) => { const s = lstatSync(path.join(contenu, f)); if (s.isSymbolicLink()) non(`Lien refusé dans le ZIP : ${f}`); return s.isFile(); });
  const ou = fichiers.find((f) => path.basename(f) === 'manifeste.json');
  if (!ou) return { problemes: ['manifeste.json absent : correspondances à établir à la main, avec l’accord écrit de Quentin sous les yeux.'], fichiers, photos: [] as (PhotoLot & { largeur?: number; hauteur?: number })[] };
  const m = json(readFileSync(path.join(contenu, ou)), 'manifeste.json') as { lot: string; photos: PhotoLot[] }, base = path.dirname(ou), vus = new Set<string>();
  if (m.lot !== lot) problemes.push(`Le manifeste parle du lot « ${m.lot} ».`);
  const photos = await Promise.all((m.photos ?? []).map(async (p) => {
    const nom = `Photo ${p.numero}`, voulu = path.join(base, String(p.fichier)).normalize('NFC'), rel = fichiers.find((f) => f.normalize('NFC') === voulu); // macOS décompose les accents
    if (!rel) { problemes.push(`${nom} : fichier absent (${p.fichier}).`); return p; }
    vus.add(rel);
    const b = readFileSync(path.join(contenu, rel)), d = await sharp(b).metadata().catch(() => null);
    if (p.statut !== 'validee') problemes.push(`${nom} : statut « ${p.statut} », elle n’avait pas à être transmise.`);
    if (p.sha256 !== sha(b)) problemes.push(`${nom} : empreinte différente du manifeste.`);
    if (!p.cafe || !p.adresse || !p.sujet || !p.description) problemes.push(`${nom} : café, adresse, sujet ou description manquant.`);
    if (p.focal && !(p.focal.x >= 0 && p.focal.x <= 1 && p.focal.y >= 0 && p.focal.y <= 1)) problemes.push(`${nom} : point focal hors de 0 à 1.`);
    if (!d) problemes.push(`${nom} : image illisible.`); else if (Math.max(d.width, d.height) < 2000) problemes.push(`${nom} : ${d.width} × ${d.height} px, trop petite pour un fichier maître (2000 px au moins).`);
    return { ...p, ...(d ? { largeur: d.width, hauteur: d.height } : {}) };
  }));
  const numeros = photos.map((p) => `${p.cafe} ${p.numero}`);
  if (new Set(numeros).size !== numeros.length) problemes.push('Deux photos portent le même numéro pour un même café.');
  for (const f of fichiers) if (f !== ou && !vus.has(f)) problemes.push(`Fichier absent du manifeste, à ne pas publier : ${f}`);
  return { problemes, fichiers, photos };
}

async function recevoir(lot: string) {
  if (!/^WC-\d{8}-[A-Za-z0-9-]{1,60}$/.test(lot)) non('--lot attend un identifiant comme WC-20270102-Liege-xxxx.');
  const lots = path.join(PRIVE, 'lots'), final = path.join(lots, lot), vu = path.join(lots, `${lot}.sha256`), cle = path.join(PRIVE, 'cles/photos-age.txt');
  const git = (...a: string[]) => execFileSync('git', a, { cwd: import.meta.dirname, maxBuffer: 2 ** 30, stdio: ['ignore', 'pipe', 'pipe'] });
  // Sans --depth : il marquerait tout le dépôt du Mac comme incomplet, copies de travail comprises.
  let tete = '';
  try { git('fetch', '--quiet', 'origin', `refs/heads/depot/photos/${lot}`); tete = git('rev-parse', 'FETCH_HEAD').toString().trim(); } catch { if (!existsSync(final)) non(`Rien reçu : la branche depot/photos/${lot} n’existe pas, ou GitHub ne répond pas.`); }
  const lire = (nom: string) => { try { return git('show', `${tete}:depot-photos/${lot}/${nom}`); } catch { return non(`${nom} manque dans le dépôt : envoi incomplet.`); } };
  // Déjà là : on le garde, sauf si un envoi corrigé est arrivé sous le même nom.
  const empreinte = tete ? sha(lire('lot.json')) : '', deja = existsSync(final) && (!tete || (existsSync(vu) && readFileSync(vu, 'utf8') === empreinte));
  if (!deja) {
    if (!existsSync(cle)) non(`Clé privée absente de ce Mac : ${cle}`);
    const secret = readFileSync(cle, 'utf8').split('\n').find((l) => l.startsWith('AGE-SECRET-KEY-'))?.trim() ?? non('Clé privée illisible.');
    const zip = await dechiffrer(lot, lire, secret);
    mkdirSync(lots, { recursive: true, mode: 0o700 });
    // À côté puis renommé : un dossier de lot présent est toujours complet. L'envoi précédent est gardé.
    const temp = mkdtempSync(path.join(lots, '.recu-'));
    try {
      extraire(zip, temp);
      if (existsSync(final)) renameSync(final, `${final}.avant-${Date.now()}`);
      renameSync(path.join(temp, 'contenu'), final);
      writeFileSync(vu, empreinte);
    } finally { rmSync(temp, { recursive: true, force: true }); }
  }
  return { lot, dossier: final, deja, ...await controler(lot, final) };
}

if (process.argv[1] === import.meta.filename) {
  const { values, positionals } = parseArgs({ options: { lot: { type: 'string' } }, allowPositionals: true });
  try {
    if (positionals[0] !== 'recevoir' || !values.lot) non('Usage : npx tsx scripts/photos/lot.ts recevoir --lot <identifiant>');
    const out = await recevoir(values.lot!);
    console.log(JSON.stringify(out, null, 2));
    if (out.problemes.length) process.exitCode = 1;
  } catch (e) { if (!(e instanceof LotError)) throw e; console.error(`✗ ${e.message}`); process.exitCode = 1; }
}
