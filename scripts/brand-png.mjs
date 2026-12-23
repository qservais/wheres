// Régénère les PNG de marque (favicon, icônes d'app, carte de partage de la ville, logo des e-mails) à partir des SVG du kit dans public/brand/.
// Les images de partage (og-default.png, og/*.png) viennent de scripts/og-images.ts.
// Usage : node scripts/brand-png.mjs
import sharp from 'sharp';
import { mkdirSync, readdirSync, readFileSync } from 'node:fs';

const dir = new URL('../public/brand/', import.meta.url);
const svg = (f) => readFileSync(new URL(`logos/${f}`, dir));
const CREMA = '#F5EDDA';
const CARDAMOME = '#1E4A37';
const out = (f) => new URL(f, dir).pathname;

const render = (f, size) => sharp(svg(f), { density: 72 * Math.ceil(size / 64) }).resize(size, size).png();

await render('favicon.svg', 32).toFile(out('favicon-32.png'));
// iOS remplit la transparence en noir : coins aplatis en Cardamome.
await render('app-icon.svg', 180).flatten({ background: CARDAMOME }).toFile(out('favicon-180.png'));
await render('app-icon.svg', 192).toFile(out('icon-192.png'));
await render('app-icon.svg', 512).toFile(out('icon-512.png'));

// Maskable : aplat plein cadre, le W? dans la zone sûre (80 % central).
const inner = await render('app-icon.svg', 410).toBuffer();
await sharp({ create: { width: 512, height: 512, channels: 4, background: CARDAMOME } })
  .composite([{ input: inner, gravity: 'center' }]).png().toFile(out('icon-maskable-512.png'));

// Partage de la page ville : la carte illustrée du kit, entière, sur papier Crema (les aperçus de lien ne lisent pas le SVG).
await sharp(readFileSync(new URL('maps/liege-landscape.svg', dir)), { density: 144 }).resize(1200, 630, { fit: 'contain', background: CREMA }).png({ palette: true }).toFile(out('maps/liege-og.png'));

// E-mails : logo horizontal en PNG (les clients mail ne lisent pas le SVG), 2× pour un affichage à 240 × 40.
await sharp(svg('logo-horizontal.svg'), { density: 216 }).resize({ width: 480 }).png().toFile(out('logo-email.png'));

// Stickers pour l'iPhone (widget et iMessage, src/lib/stickers.ts stickerPng) : 408 × 408, moins de 500 Ko (limite d'Apple).
for (const sub of ['', 'quartiers/', 'partenaires/']) {
  mkdirSync(new URL(`stickers/png/${sub}`, dir), { recursive: true });
  for (const f of readdirSync(new URL(`stickers/${sub}`, dir)).filter((x) => x.endsWith('.svg'))) {
    await sharp(readFileSync(new URL(`stickers/${sub}${f}`, dir)), { density: 144 }).resize(408, 408, { fit: 'contain', background: '#0000' }).png({ palette: true }).toFile(out(`stickers/png/${sub}${f.replace('.svg', '.png')}`));
  }
}

// Icônes de l'extension iMessage, à partir de l'icône de l'app : carrées, et 4:3 sur le même aplat.
const ios = new URL('../mobile/ios/App/', import.meta.url);
const set = new URL('Stickers/Assets.xcassets/iMessage%20App%20Icon.stickersiconset/', ios);
const appIcon = readFileSync(new URL('App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', ios));
const [r, g, b] = await sharp(appIcon).extract({ left: 0, top: 0, width: 1, height: 1 }).removeAlpha().raw().toBuffer();
for (const { filename, size, scale } of JSON.parse(readFileSync(new URL('Contents.json', set))).images) {
  const [w, h] = size.split('x').map((n) => Math.round(parseFloat(n) * parseInt(scale)));
  await sharp(appIcon).resize(w, h, { fit: 'contain', background: { r, g, b } }).flatten({ background: { r, g, b } }).png().toFile(new URL(filename, set).pathname.replaceAll('%20', ' '));
}

console.log('PNG de marque régénérés dans public/brand/');
