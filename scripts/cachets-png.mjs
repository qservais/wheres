// Les cachets du passeport pour l'app iPhone (mobile/ios/App/App/Passport/PassportKit.swift), pris sur les dix matrices du site.
//   node scripts/cachets-png.mjs
// Une image n'est qu'une opacité : l'app donne l'encre, et écrit la date elle-même.
import { chromium } from 'playwright';
import sharp from 'sharp';
import { copyFile, mkdir, readFile, writeFile } from 'node:fs/promises';

const root = 'mobile/ios/App/App/Assets.xcassets/Ame', info = { author: 'xcode', version: 1 };
const json = (path, value) => writeFile(path, JSON.stringify(value, null, 2) + '\n');
const group = async (name) => { await mkdir(`${root}/${name}`, { recursive: true }); await json(`${root}/${name}/Contents.json`, { info }); };
const set = async (dir, name, template) => {
  const at = `${root}/${dir}/${name}.imageset`, filename = `${name.toLowerCase()}@3x.png`;
  await mkdir(at, { recursive: true });
  await json(`${at}/Contents.json`, { images: [{ filename, idiom: 'universal', scale: '3x' }], info, ...(template && { properties: { 'template-rendering-intent': 'template' } }) });
  return `${at}/${filename}`;
};

const browser = await chromium.launch();
/** Un SVG noir sur blanc : le noir devient l'encre, le blanc le vide. Deux canaux suffisent, un gris nul et l'opacité. */
const ink = async (path, svg, width, height) => {
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 3 });
  await page.setContent(`<style>*{margin:0}body{background:#fff}svg{display:block;width:${width}px;height:${height}px}</style>${svg}`);
  await page.evaluate(() => document.fonts.ready);
  const { data, info: size } = await sharp(await page.screenshot()).greyscale().raw().toBuffer({ resolveWithObject: true });
  await page.close();
  const out = Buffer.alloc(size.width * size.height * 2);
  for (let i = 0; i < size.width * size.height; i++) out[i * 2 + 1] = 255 - data[i * size.channels];
  await sharp(out, { raw: { width: size.width, height: size.height, channels: 2 } }).toColourspace('b-w').png({ compressionLevel: 9 }).toFile(path);
};

await group('Encre');
for (const t of JSON.parse(await readFile('src/lib/stamp-templates.json', 'utf8'))) {
  const svg = (body) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${t.viewBox}" color="#000" fill="#000">${body}</svg>`;
  await ink(await set('Encre', `Cachet-${t.id}`, true), svg(t.frame), 360, 212);
  // Le masque du site retire les points noirs : on garde ces points, l'app les efface.
  await ink(await set('Encre', `Usure-${t.id}`, true), svg(t.mask.replace(/<\/?mask[^>]*>|<rect[^>]*>/g, '')), 360, 212);
}

await group('Passeport');
// L'Inter du site : ces deux dessins portent leurs mots.
const inter = (await readFile('public/fonts/inter-latin-wght.woff2')).toString('base64');
for (const [file, name] of [['identity-member', 'Identity-member'], ['visa-city-generic', 'Visa-city-generic']]) {
  const svg = (await readFile(`public/brand/stamps/${file}.svg`, 'utf8')).replaceAll('#F5EDDA', '#fff').replaceAll(/#(1E4A37|2044B8)/g, '#000');
  await ink(await set('Passeport', name, true), `<style>@font-face{font-family:Inter;src:url(data:font/woff2;base64,${inter});font-weight:100 900}</style>${svg}`, 240, 240);
}
await copyFile('public/brand/city-stamps/png/liege.png', await set('Passeport', 'TimbreLiege', false));
await browser.close();
