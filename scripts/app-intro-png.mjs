// Dessins de l'animation d'ouverture de l'app iPhone (mobile/ios/App/App/LaunchIntro.swift), pris sur l'intro du site elle-même.
//   npm run dev, puis : node scripts/app-intro-png.mjs [http://localhost:4321]
import { chromium } from 'playwright';
import sharp from 'sharp';
import { mkdir, writeFile } from 'node:fs/promises';

const base = process.argv[2] ?? 'http://localhost:4321', dir = 'mobile/ios/App/App/Assets.xcassets/Intro';
const info = { author: 'xcode', version: 1 };
await mkdir(dir, { recursive: true });
await writeFile(`${dir}/Contents.json`, JSON.stringify({ info }, null, 2) + '\n');
const save = async (name, png) => {
  const set = `${dir}/Intro${name}.imageset`;
  await mkdir(set, { recursive: true });
  await sharp(png).png({ palette: true, quality: 95 }).toFile(`${set}/${name}@3x.png`);
  await writeFile(`${set}/Contents.json`, JSON.stringify({ images: [{ filename: `${name}@3x.png`, idiom: 'universal', scale: '3x' }], info }, null, 2) + '\n');
};

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 3 });
await page.goto(`${base}/fr/?intro=return`);
// L'intro figée, au repos, seule sur un fond transparent.
await page.evaluate(async () => {
  await document.fonts.ready;
  const intro = document.querySelector('.wc-intro').cloneNode(true), host = document.querySelector('.wc-intro-host').cloneNode();
  host.append(intro);
  document.body.replaceChildren(host);
  document.head.insertAdjacentHTML('beforeend', '<style>html, body, .wc-intro__return { background: none !important } .wc-intro * { visibility: hidden; transform: none !important; opacity: 1 !important } .seul, .seul *, .seul::before { visibility: visible !important }</style>');
});
const shot = async (name, sel, pad = 0) => {
  await page.evaluate((s) => { document.querySelectorAll('.seul').forEach((e) => e.classList.remove('seul')); document.querySelector(s).classList.add('seul'); }, sel);
  const r = await page.locator(sel).boundingBox();
  await save(name, await page.screenshot({ omitBackground: true, clip: { x: r.x - pad, y: r.y - pad, width: r.width + 2 * pad, height: r.height + 2 * pad } }));
};
await shot('Book', '.wc-intro__book', 8); // l'ombre dépasse
await shot('Seal', '.wc-intro__seal');
for (let i = 0; i < 4; i++) {
  await page.evaluate((f) => { document.querySelector('.wc-intro__check-in').style.backgroundPosition = `${(f * 100) / 3}% 0`; }, i);
  await shot(`Bean${i}`, '.wc-intro__check-in');
}
for (const [name, text] of [['Back', 'On repart en exploration ?'], ['First', 'Le prochain café t’attend.']]) {
  await page.evaluate((t) => { document.querySelector('.wc-intro__return-text').textContent = t; }, text);
  await shot(name, '.wc-intro__return-text');
}
await browser.close();
