// Régénère les PNG de marque (favicon, icônes d'app, image OG) à partir des SVG du kit dans public/brand/logos/.
// Usage : node scripts/brand-png.mjs
import sharp from 'sharp';
import { readFileSync } from 'node:fs';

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

// OG par défaut : logo principal centré sur papier Crema.
const logo = await sharp(svg('logo-primary.svg'), { density: 200 }).resize({ height: 460 }).png().toBuffer();
await sharp({ create: { width: 1200, height: 630, channels: 4, background: CREMA } })
  .composite([{ input: logo, gravity: 'center' }]).png().toFile(out('og-default.png'));

// Partage de la page ville : la carte illustrée du kit, entière, sur papier Crema (les aperçus de lien ne lisent pas le SVG).
await sharp(readFileSync(new URL('maps/liege-landscape.svg', dir)), { density: 144 }).resize(1200, 630, { fit: 'contain', background: CREMA }).png({ palette: true }).toFile(out('maps/liege-og.png'));

// E-mails : logo horizontal en PNG (les clients mail ne lisent pas le SVG), 2× pour un affichage à 240 × 40.
await sharp(svg('logo-horizontal.svg'), { density: 216 }).resize({ width: 480 }).png().toFile(out('logo-email.png'));

console.log('PNG de marque régénérés dans public/brand/');
