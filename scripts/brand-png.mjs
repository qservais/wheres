// Régénère les PNG de marque (favicon, icônes d'app, carte de partage de la ville, logo des e-mails) à partir des SVG du kit dans public/brand/.
// Les images de partage (og-default.png, og/*.png) viennent de scripts/og-images.ts.
// Usage : node scripts/brand-png.mjs
import sharp from 'sharp';
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';

const dir = new URL('../public/brand/', import.meta.url);
const svg = (f) => readFileSync(new URL(`logos/${f}`, dir));
const CREMA = '#F5EDDA';
const out = (f) => new URL(f, dir).pathname;

const render = (f, size) => sharp(svg(f), { density: 72 * Math.ceil(size / 64) }).resize(size, size).png();

await render('favicon.svg', 32).toFile(out('favicon-32.png'));
// Icône de l'app et de l'écran d'accueil : le grain qui guette, plein cadre et sans transparence (chaque téléphone arrondit lui-même).
await render('app-icon.svg', 180).flatten().toFile(out('favicon-180.png'));
await render('app-icon.svg', 192).toFile(out('icon-192.png'));
await render('app-icon.svg', 512).toFile(out('icon-512.png'));

// Maskable : le même plein cadre, le visage tient dans la zone sûre (80 % central).
await render('app-icon.svg', 512).toFile(out('icon-maskable-512.png'));

// Partage de la page ville : la carte illustrée du kit, entière, sur papier Crema (les aperçus de lien ne lisent pas le SVG).
await sharp(readFileSync(new URL('maps/liege-landscape.svg', dir)), { density: 144 }).resize(1200, 630, { fit: 'contain', background: CREMA }).png({ palette: true }).toFile(out('maps/liege-og.png'));

// E-mails : logo horizontal en PNG (les clients mail ne lisent pas le SVG), 2× pour un affichage à 240 × 40.
await sharp(svg('logo-horizontal.svg'), { density: 216 }).resize({ width: 480 }).png().toFile(out('logo-email.png'));

// Stickers pour l'iPhone (widget et iMessage, src/lib/stickers.ts stickerPng) : 408 × 408, moins de 500 Ko (limite d'Apple).
for (const sub of ['', 'quartiers/', 'partenaires/', 'eclaireurs/', 'premium/']) {
  mkdirSync(new URL(`stickers/png/${sub}`, dir), { recursive: true });
  for (const f of readdirSync(new URL(`stickers/${sub}`, dir)).filter((x) => x.endsWith('.svg'))) {
    await sharp(readFileSync(new URL(`stickers/${sub}${f}`, dir)), { density: 144 }).resize(408, 408, { fit: 'contain', background: '#0000' }).png({ palette: true }).toFile(out(`stickers/png/${sub}${f.replace('.svg', '.png')}`));
  }
}

// Écrans natifs du Passeport : timbres de ville (src/lib/city-stamps.ts stampPng), et stickers secrets, hors de public/ : /api/me/secrets/ ne les sert qu'à qui les a.
mkdirSync(new URL('city-stamps/png/', dir), { recursive: true });
for (const f of readdirSync(new URL('city-stamps/', dir)).filter((x) => x.endsWith('.svg'))) await sharp(readFileSync(new URL(`city-stamps/${f}`, dir)), { density: 216 }).resize(800, 800, { fit: 'inside' }).png({ palette: true }).toFile(out(`city-stamps/png/${f.replace('.svg', '.png')}`));
const secret = new URL('../src/secret/scc/', import.meta.url);
mkdirSync(new URL('png/', secret), { recursive: true });
for (const f of readdirSync(secret).filter((x) => x.endsWith('.svg'))) await sharp(readFileSync(new URL(f, secret)), { density: 144 }).resize(408, 408, { fit: 'contain', background: '#0000' }).png({ palette: true }).toFile(new URL(`png/${f.replace('.svg', '.png')}`, secret).pathname);

// Icône de l'app iPhone et sources de `npm run assets` (mobile/). Android garde le personnage entier, que son masque et sa parallaxe ne coupent pas.
const mobile = new URL('../mobile/', import.meta.url);
for (const f of ['assets/icon-only.png', 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png']) await render('app-icon.svg', 1024).flatten().toFile(new URL(f, mobile).pathname);

// Icônes de l'extension iMessage : carrées, et 4:3 avec le même dessin élargi sur les côtés (le carré y couperait le bras et le sac).
const ios = new URL('../mobile/ios/App/', import.meta.url);
const set = new URL('Stickers/Assets.xcassets/iMessage%20App%20Icon.stickersiconset/', ios);
const wide = Buffer.from(svg('app-icon.svg').toString().replace('viewBox="0 0 512 512"', 'viewBox="-86 0 684 513"').replace('<rect width="512" height="512"', '<rect x="-86" width="684" height="513"'));
for (const { filename, size, scale } of JSON.parse(readFileSync(new URL('Contents.json', set))).images) {
  const [w, h] = size.split('x').map((n) => Math.round(parseFloat(n) * parseInt(scale)));
  await sharp(w === h ? svg('app-icon.svg') : wide, { density: 72 * Math.ceil(w / 512) }).resize(w, h, { fit: 'cover' }).flatten().png().toFile(new URL(filename, set).pathname.replaceAll('%20', ' '));
}

// Poses des widgets (NearbyCarte.swift) : le trait seul, que l'iPhone teinte selon le jour, la nuit ou la couleur choisie. 104 pt en 3×.
for (const [name, pose] of [['Mascotte', '04-nearby'], ['Pause', '05-coffee-break'], ['Guet', '17-lookout'], ['Collection', '08-collection'], ['Ferme', '23-closed']]) {
  const to = new URL(`Widget/Assets.xcassets/${name}.imageset/`, ios).pathname;
  mkdirSync(to, { recursive: true });
  await sharp(readFileSync(new URL(`mascots/${pose}.svg`, dir)), { density: 300 }).trim().resize(312, 312, { fit: 'contain', background: '#0000' }).png({ palette: true }).toFile(`${to}${name.toLowerCase()}.png`);
  writeFileSync(`${to}Contents.json`, JSON.stringify({ images: [{ filename: `${name.toLowerCase()}.png`, idiom: 'universal', scale: '3x' }], info: { author: 'xcode', version: 1 }, properties: { 'template-rendering-intent': 'template' } }, null, 2) + '\n');
}

// Coffee Tour (TourActivity.swift) : le grain qui marche, attend ou fête l'arrivée.
for (const [name, pose] of [['TourMarche', '02-explore'], ['TourPause', '11-waiting'], ['TourArrivee', '22-celebrate']]) {
  const to = new URL(`Widget/Assets.xcassets/${name}.imageset/`, ios).pathname;
  mkdirSync(to, { recursive: true });
  await sharp(readFileSync(new URL(`mascots/${pose}.svg`, dir)), { density: 300 }).trim().resize(312, 288, { fit: 'inside' }).png({ palette: true }).toFile(`${to}${name.toLowerCase()}.png`);
  writeFileSync(`${to}Contents.json`, JSON.stringify({ images: [{ filename: `${name.toLowerCase()}.png`, idiom: 'universal', scale: '3x' }], info: { author: 'xcode', version: 1 }, properties: { 'template-rendering-intent': 'template' } }, null, 2) + '\n');
}

// Widget de l'écran verrouillé : le grain au latte en silhouette blanche, traits évidés (iOS n'y lit que l'opacité). 46 pt en 3×.
{
  const { data, info: { width, height } } = await sharp(readFileSync(new URL('mascots/18-latte.svg', dir)), { density: 600 })
    .trim().resize(600, 600, { fit: 'contain', background: '#0000' }).extend({ top: 4, bottom: 4, left: 4, right: 4, background: '#0000' }).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  // Zones claires fermées par les traits : on garde les grandes du personnage. Dehors le fond, le tabouret et les jambes (le vide entre les pieds passerait pour du plein), la mousse et la sangle, illisibles à 46 pt.
  const clear = (p) => data[p * 4 + 3] < 250, seen = new Uint8Array(width * height), white = Buffer.alloc(data.length, 255);
  for (let p = 3; p < white.length; p += 4) white[p] = 0;
  for (let i = 0; i < seen.length; i++) {
    if (seen[i] || !clear(i)) continue;
    const zone = [i]; let sum = 0; seen[i] = 1;
    for (let k = 0; k < zone.length; k++) {
      const p = zone[k], x = p % width; sum += Math.floor(p / width);
      for (const q of [x ? p - 1 : -1, x < width - 1 ? p + 1 : -1, p - width, p + width]) if (q >= 0 && q < seen.length && !seen[q] && clear(q)) { seen[q] = 1; zone.push(q); }
    }
    if (i && zone.length > 2000 && sum / zone.length < 480) for (const p of zone) white[p * 4 + 3] = 255 - data[p * 4 + 3];
  }
  const full = await sharp(white, { raw: { width, height, channels: 4 } }).png().toBuffer();
  const body = await sharp(full).trim().extend({ top: 6, bottom: 6, left: 6, right: 6, background: '#0000' }).toBuffer();
  await sharp(body).resize(138, 138, { fit: 'contain', background: '#0000' }).png().toFile(new URL('Widget/Assets.xcassets/Silhouette.imageset/silhouette.png', ios).pathname);
}

console.log('PNG de marque régénérés dans public/brand/');
