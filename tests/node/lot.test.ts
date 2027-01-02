// Un lot chiffré par le script de ChatGPT (Python) se déchiffre ici, et rien d'abîmé, d'étranger ou de non validé ne passe.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { after, test } from 'node:test';
import { Encrypter, generateX25519Identity, identityToRecipient } from 'age-encryption';
import sharp from 'sharp';
import { controler, dechiffrer, extraire } from '../../scripts/photos/lot';

const dir = mkdtempSync(path.join(tmpdir(), 'wc-lot-')), LOT = 'WC-20270102-Essai-1';
after(() => rmSync(dir, { recursive: true, force: true }));
const sha = (b: Buffer) => createHash('sha256').update(b).digest('hex');
const python = (() => { try { execFileSync('python3', ['-c', 'import cryptography'], { stdio: 'pipe' }); return true; } catch { return false; } })();

async function zip(nom: string, change: (m: { lot: string; photos: Record<string, unknown>[] }) => void = () => {}, extra?: string) {
  const d = path.join(dir, nom);
  mkdirSync(path.join(d, 'photos'), { recursive: true });
  const b = await sharp({ create: { width: 2000, height: 1500, channels: 3, background: '#c33' } }).jpeg().toBuffer();
  writeFileSync(path.join(d, 'photos/01.jpg'), b);
  if (extra) writeFileSync(path.join(d, 'photos', extra), b);
  const m = { lot: LOT, photos: [{ numero: '01', fichier: 'photos/01.jpg', sha256: sha(b), cafe: 'Essai', adresse: 'Rue 1', statut: 'validee', sujet: 'devanture', description: 'La devanture', focal: { x: 0.5, y: 0.4 } }] };
  change(m);
  writeFileSync(path.join(d, 'manifeste.json'), JSON.stringify(m));
  execFileSync('zip', ['-q', '-r', `../${nom}.zip`, '.'], { cwd: d });
  return path.join(dir, `${nom}.zip`);
}
const ouvrir = async (fichier: string) => { const d = mkdtempSync(path.join(dir, 'x-')); extraire(readFileSync(fichier), d); return controler(LOT, path.join(d, 'contenu')); };

test('chiffré en Python, déchiffré ici, en plusieurs morceaux', { skip: !python && 'module Python cryptography absent' }, async () => {
  const cle = await generateX25519Identity(), source = await zip('bon'), sortie = path.join(dir, 'envoi');
  execFileSync('python3', [path.resolve('scripts/photos/chiffrer.py'), source, LOT, sortie, '0.0005'], { env: { ...process.env, CLE_AGE: await identityToRecipient(cle) } });
  assert.ok(readdirSync(sortie).length > 3, 'au moins trois morceaux et la fiche');
  const lire = (n: string) => readFileSync(path.join(sortie, n));
  assert.deepEqual(await dechiffrer(LOT, lire, cle), readFileSync(source));
  await assert.rejects(dechiffrer(LOT, lire, await generateX25519Identity()), /pas chiffré pour la clé/);
  await assert.rejects(dechiffrer('WC-20270102-Autre', lire, cle), /annonce/);
  await assert.rejects(dechiffrer(LOT, (n) => (n.endsWith('.002') ? Buffer.from('x') : lire(n)), cle), /\.002 est abîmé/);
});

test('captures chiffrées ici, ouvertes par le script de ChatGPT (Python) avec sa propre clé', { skip: !python && 'module Python cryptography absent' }, async () => {
  const py = (...args: string[]) => execFileSync('python3', [path.resolve('scripts/photos/ouvrir.py'), ...args], { encoding: 'utf8', stdio: 'pipe', env: { ...process.env, PYTHONDONTWRITEBYTECODE: '1' } });
  const cle = path.join(dir, 'cle-chatgpt'), sortie = path.join(dir, 'captures.zip'), clair = Buffer.alloc(150_000, 'photo');
  const publique = py('cle', cle).trim().split(' ').at(-1)!;
  assert.throws(() => py('cle', cle), /FileExistsError/, 'une clé existante n’est jamais écrasée');
  const e = new Encrypter();
  e.addRecipient(await identityToRecipient(await generateX25519Identity())); // un autre destinataire d'abord
  e.addRecipient(publique);
  const chiffre = await e.encrypt(clair), moitie = [1, 2].map((n) => path.join(dir, `captures.zip.age.00${n}`));
  writeFileSync(moitie[0], chiffre.subarray(0, 70_000)); writeFileSync(moitie[1], chiffre.subarray(70_000));
  py('ouvrir', cle, sortie, ...moitie);
  assert.deepEqual(readFileSync(sortie), clair);
  assert.throws(() => py('ouvrir', cle, sortie, moitie[0]), /morceau manquant/);
  py('cle', `${cle}-autre`);
  assert.throws(() => py('ouvrir', `${cle}-autre`, sortie, ...moitie), /pas chiffré pour cette clé/);
});

test('un lot conforme passe ; photo en attente, image en trop, empreinte ou lot différents sont signalés', async () => {
  assert.deepEqual((await ouvrir(await zip('ok'))).problemes, []);
  const dit = async (nom: string, change?: Parameters<typeof zip>[1], extra?: string) => (await ouvrir(await zip(nom, change, extra))).problemes.join(' ');
  assert.match(await dit('attente', (m) => { m.photos[0].statut = 'en attente'; }), /n’avait pas à être transmise/);
  assert.match(await dit('trop', undefined, '07.jpg'), /à ne pas publier : photos\/07\.jpg/);
  assert.match(await dit('note', undefined, 'notes.tif'), /notes\.tif/);
  assert.match(await dit('sha', (m) => { m.photos[0].sha256 = '0'; }), /empreinte différente/);
  assert.match(await dit('lot', (m) => { m.lot = 'WC-20270101-X'; }), /parle du lot/);
});

test('un chemin qui sort du dossier ou un faux ZIP est refusé', () => {
  const f = path.join(dir, 'piege.zip');
  execFileSync('python3', ['-c', `import zipfile\nz=zipfile.ZipFile(${JSON.stringify(f)},'w')\nz.writestr('../dehors.jpg','x')\nz.close()`]);
  assert.throws(() => extraire(readFileSync(f), mkdtempSync(path.join(dir, 'p-'))), /Nom de fichier refusé/);
  assert.throws(() => extraire(Buffer.from('rien'), mkdtempSync(path.join(dir, 'v-'))), /ZIP vide ou illisible/);
});
