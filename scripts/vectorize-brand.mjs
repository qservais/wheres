// Vectorise le wordmark 6C et le monogramme W depuis brand/reference/, compare au raster,
// puis génère toutes les déclinaisons dans public/brand/.
// Prérequis : node scripts/extract-brand.mjs && npm --prefix brand install
// Usage : node scripts/vectorize-brand.mjs
import { writeFileSync, mkdirSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(new URL('../brand/package.json', import.meta.url));
const sharp = require('sharp');
const potrace = require('potrace');
const { optimize } = require('svgo');
const { Resvg } = require('@resvg/resvg-js');
const opentype = require('opentype.js');

const root = new URL('../', import.meta.url).pathname;
const REF = `${root}brand/reference/`;
const SRC = `${root}brand/src/`;
const CMP = `${root}brand/compare/`;
const PUB = `${root}public/brand/`;
for (const d of [SRC, CMP, PUB]) mkdirSync(d, { recursive: true });

const C = { forest: '#143D25', cream: '#F5E9D4', orange: '#D45C1B', espresso: '#25251D' };
const UP = 4; // suréchantillonnage avant seuillage : bords sub-pixel plus justes pour potrace

// ---------- 1. Tracé ----------
// crop = zone de la référence ; invert = encre claire sur fond foncé
const SOURCES = {
  wordmark: { file: 'wheres-coffee-logo-system.png', crop: { left: 112, top: 40, width: 580, height: 312 }, invert: false },
  w: { file: 'wheres-coffee-w-favicon-reference.png', crop: { left: 11, top: 36, width: 242, height: 178 }, invert: true },
};

async function mask(src, scale) {
  let img = sharp(REF + src.file).extract(src.crop).removeAlpha().greyscale();
  if (src.invert) img = img.negate();
  return img
    .resize(src.crop.width * scale, src.crop.height * scale, { kernel: 'lanczos3' })
    .blur(scale > 1 ? 0.9 * scale : 0.3)
    .threshold(128)
    .png()
    .toBuffer();
}

const trace = (buf) =>
  new Promise((ok, ko) =>
    potrace.trace(buf, { threshold: 128, turdSize: 40 * UP * UP, alphaMax: 1.0, optCurve: true, optTolerance: 0.5 }, (e, svg) =>
      e ? ko(e) : ok(svg.match(/ d="([^"]+)"/)[1])));

// bbox de l'encre (pixels noirs) dans un PNG binaire
async function inkBox(buf) {
  const { data, info } = await sharp(buf).greyscale().raw().toBuffer({ resolveWithObject: true });
  let x0 = Infinity, y0 = Infinity, x1 = -1, y1 = -1;
  for (let y = 0; y < info.height; y++)
    for (let x = 0; x < info.width; x++)
      if (data[y * info.width + x] < 128) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
  return { x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1 };
}

function svgoPath(svg) {
  return optimize(svg, {
    multipass: true,
    floatPrecision: 2,
    plugins: [{ name: 'preset-default', params: { overrides: { convertPathData: { floatPrecision: 2 } } } }],
  }).data;
}

// path potrace (coordonnées ×UP, absolues) → path optimisé en pixels de référence, origine sur box
function fit(d, box) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg"><path transform="scale(${1 / UP}) translate(${-box.x} ${-box.y})" d="${d}"/></svg>`;
  return svgoPath(svg).match(/ d="([^"]+)"/)[1];
}

const shapes = {};
for (const [name, src] of Object.entries(SOURCES)) {
  const hi = await mask(src, UP);
  const box = await inkBox(hi);
  const d = await trace(hi);
  // ramène l'origine sur la bbox et l'échelle en pixels de référence (÷UP) ; svgo intègre la transformation au path
  const opt = svgoPath(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${box.w / UP} ${box.h / UP}"><path fill-rule="evenodd" d="${fit(d, box)}"/></svg>`);
  const pathD = opt.match(/ d="([^"]+)"/)[1];
  shapes[name] = { d: pathD, raw: d, w: box.w / UP, h: box.h / UP, src, box };
  writeFileSync(`${SRC}${name}.svg`, opt);
  console.log(`${name}: viewBox ${box.w / UP}×${box.h / UP}, ${pathD.length} car., ${(pathD.match(/[Mm]/g) || []).length} sous-chemins`);
}

// ---------- 2. Comparaison visuelle (référence | rendu SVG | superposition) ----------
const render = (svg, width) => Buffer.from(new Resvg(svg, { fitTo: { mode: 'width', value: width }, background: '#ffffff' }).render().asPng());

for (const [name, s] of Object.entries(shapes)) {
  const Z = 3; // zoom d'affichage
  const ref = await mask(s.src, Z); // référence seuillée, rendue au même zoom
  const W = s.src.crop.width * Z, H = s.src.crop.height * Z;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="${-s.box.x / UP} ${-s.box.y / UP} ${s.src.crop.width} ${s.src.crop.height}"><rect x="-999" y="-999" width="9999" height="9999" fill="#fff"/><path fill="#000" fill-rule="evenodd" d="${s.d}"/></svg>`;
  const mine = render(svg, W);
  const a = (await sharp(ref).greyscale().raw().toBuffer());
  const b = (await sharp(mine).greyscale().raw().toBuffer());
  const ov = Buffer.alloc(W * H * 3);
  let inter = 0, uni = 0, onlyRef = 0, onlyMine = 0;
  for (let i = 0; i < W * H; i++) {
    const r = a[i] < 128, m = b[i] < 128;
    if (r && m) inter++;
    if (r || m) uni++;
    if (r && !m) onlyRef++;
    if (m && !r) onlyMine++;
    const [R, G, B] = r && m ? [60, 60, 60] : r ? [230, 30, 30] : m ? [30, 90, 230] : [255, 255, 255];
    ov[i * 3] = R; ov[i * 3 + 1] = G; ov[i * 3 + 2] = B;
  }
  const iou = inter / uni;
  const ovPng = await sharp(ov, { raw: { width: W, height: H, channels: 3 } }).png().toBuffer();
  const orig = await sharp(REF + s.src.file).extract(s.src.crop).resize(W, H, { kernel: 'nearest' }).png().toBuffer();
  await sharp({ create: { width: W * 3 + 40, height: H, channels: 3, background: '#fff' } })
    .composite([{ input: orig, left: 0, top: 0 }, { input: mine, left: W + 20, top: 0 }, { input: ovPng, left: 2 * W + 40, top: 0 }])
    .png().toFile(`${CMP}${name}-compare.png`);
  console.log(`${name}: IoU ${(iou * 100).toFixed(2)} % · px réf seule ${onlyRef} · px SVG seul ${onlyMine} (zoom ×${Z}) → brand/compare/${name}-compare.png`);
}


// ---------- 3. Utilitaires ----------
const num = (v) => +v.toFixed(2);
const nums = (d) => d.match(/-?\d*\.?\d+/g).map(Number);
const bboxRaw = (d) => {
  const n = nums(d), xs = n.filter((_, i) => i % 2 === 0), ys = n.filter((_, i) => i % 2 === 1);
  return { x0: Math.min(...xs), y0: Math.min(...ys), x1: Math.max(...xs), y1: Math.max(...ys) };
};
const save = (file, svg) => writeFileSync(PUB + file, svg.replace(/\n\s*/g, ''));
const svgDoc = (vb, body, label) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${vb}"${label ? ` role="img" aria-label="${label}"><title>${label}</title>` : ' aria-hidden="true">'}${body}</svg>`;
const pathEl = (d, fill, extra = '') => `<path fill="${fill}" fill-rule="evenodd"${extra} d="${d}"/>`;
const png = (svg, size, file, bg) =>
  writeFileSync(PUB + file, new Resvg(svg, { fitTo: { mode: 'width', value: size }, ...(bg ? { background: bg } : {}) }).render().asPng());

const WM = shapes.wordmark, WW = shapes.w;
const LABEL = 'Where’s Coffee?';

// ---------- 4. Wordmark : principal, crème, mono ----------
const wmVB = `0 0 ${WM.w} ${WM.h}`;
save('logo-6c.svg', svgDoc(wmVB, pathEl(WM.d, C.forest), LABEL));
save('logo-6c-cream.svg', svgDoc(wmVB, pathEl(WM.d, C.cream), LABEL));
save('logo-6c-mono.svg', svgDoc(wmVB, pathEl(WM.d, 'currentColor'), LABEL));

// ---------- 5. Monogramme W ----------
const wVB = `0 0 ${WW.w} ${WW.h}`;
save('w.svg', svgDoc(wVB, pathEl(WW.d, C.forest), 'Where’s Coffee? — W'));
save('w-cream.svg', svgDoc(wVB, pathEl(WW.d, C.cream), 'Where’s Coffee? — W'));
// W placé dans un cadre : largeur cible `w`, centré sur (cx, cy) (centre optique légèrement remonté)
const wAt = (w, cx, cy, fill) => {
  const k = w / WW.w;
  return `<path fill="${fill}" fill-rule="evenodd" transform="translate(${num(cx - w / 2)} ${num(cy - (WW.h * k) / 2)}) scale(${num(k * 1e4) / 1e4})" d="${WW.d}"/>`;
};

// ---------- 6. Wordmark sur une ligne (mêmes lettres, lignes réagencées) + compact ----------
// Les sous-chemins potrace sont absolus : on les répartit par ligne selon leur centre vertical.
const sub = WM.raw.split(/(?=M )/).map((d) => ({ d, b: bboxRaw(d) }));
const midY = WM.box.y + WM.box.h * 0.5;
const lines = [0, 1].map((li) => {
  const parts = sub.filter((p) => ((p.b.y0 + p.b.y1) / 2 < midY) === (li === 0));
  const d = parts.map((p) => p.d).join('');
  const b = bboxRaw(d);
  const box = { x: b.x0, y: b.y0, w: b.x1 - b.x0, h: b.y1 - b.y0 };
  return { d: fit(d, box), w: box.w / UP, h: box.h / UP, box, parts };
});
// ligne de base : bas du « s » final (ligne 1) et du « c » initial (ligne 2), lettres sans jambage
const outer = (ps) => ps.filter((p) => !ps.some((q) => q !== p && q.b.x0 < p.b.x0 && q.b.x1 > p.b.x1 && q.b.y0 < p.b.y0 && q.b.y1 > p.b.y1));
const base1 = (outer(lines[0].parts).sort((a, b) => b.b.x1 - a.b.x1)[0].b.y1 - lines[0].box.y) / UP;
const base2 = (outer(lines[1].parts).sort((a, b) => a.b.x0 - b.b.x0)[0].b.y1 - lines[1].box.y) / UP;
const gap = WM.h * 0.12; // espace entre « where’s » et « coffee? » ≈ espacement des mots du lettrage
const y1 = Math.max(base1, base2) - base1, y2 = Math.max(base1, base2) - base2;
const oneW = lines[0].w + gap + lines[1].w, oneH = Math.max(y1 + lines[0].h, y2 + lines[1].h);
const oneLine = (fill) =>
  `<path fill="${fill}" fill-rule="evenodd" transform="translate(0 ${num(y1)})" d="${lines[0].d}"/>` +
  `<path fill="${fill}" fill-rule="evenodd" transform="translate(${num(lines[0].w + gap)} ${num(y2)})" d="${lines[1].d}"/>`;
// compact : tuile W (option B du brief) + wordmark sur une ligne, tuile = hauteur du lettrage
const tile = oneH, tgap = tile * 0.28;
const compact = (ink, tileBg, tileInk) =>
  `<rect width="${num(tile)}" height="${num(tile)}" rx="${num(tile * 0.22)}" fill="${tileBg}"/>` + wAt(tile * 0.72, tile / 2, tile / 2, tileInk) +
  `<g transform="translate(${num(tile + tgap)} 0)">${oneLine(ink)}</g>`;
const compactVB = `0 0 ${num(tile + tgap + oneW)} ${num(oneH)}`;
save('logo-compact.svg', svgDoc(compactVB, compact(C.forest, C.forest, C.cream), LABEL));
save('logo-compact-cream.svg', svgDoc(compactVB, compact(C.cream, C.cream, C.forest), LABEL));

// ---------- 7. Favicon & icônes ----------
const tileSvg = (size, rx, wRatio, bg = C.forest, ink = C.cream) =>
  svgDoc(`0 0 ${size} ${size}`, `<rect width="${size}" height="${size}" rx="${rx}" fill="${bg}"/>` + wAt(size * wRatio, size / 2, size / 2, ink), LABEL);
const favicon = tileSvg(64, 14, 0.8); // W large : lisibilité en 16 px
save('favicon.svg', favicon);
png(favicon, 32, 'favicon-32.png');
png(tileSvg(180, 0, 0.66), 180, 'favicon-180.png'); // apple-touch : plein cadre, iOS arrondit
png(tileSvg(512, 112, 0.74), 192, 'icon-192.png');
png(tileSvg(512, 112, 0.74), 512, 'icon-512.png');
png(tileSvg(512, 0, 0.6), 512, 'icon-maskable-512.png'); // W dans la zone sûre (cercle 80 %)
writeFileSync(PUB + 'manifest.webmanifest', JSON.stringify({
  name: LABEL, short_name: LABEL, description: 'Find your next favourite coffee.',
  start_url: '/', scope: '/', display: 'standalone', theme_color: C.forest, background_color: C.cream,
  icons: [
    { src: '/brand/icon-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
    { src: '/brand/icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'any' },
    { src: '/brand/icon-maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
    { src: '/brand/favicon.svg', sizes: 'any', type: 'image/svg+xml' },
  ],
}, null, 2) + '\n');

// ---------- 8. Marqueurs carte (pointe en bas au centre : ancre = 24,58) ----------
const PIN = 'M24 58C20 49.5 5 38 5 23a19 19 0 0 1 38 0c0 15-15 26.5-19 35z';
const marker = (bg, extra = '') =>
  svgDoc('0 0 48 60', `<path d="${PIN}" fill="${bg}" stroke="${C.cream}" stroke-width="2" stroke-linejoin="round"/>` + wAt(25, 24, 23.5, C.cream) + extra);
save('marker.svg', marker(C.forest));
// visité / sélectionné : orange + pastille de validation forêt
save('marker-visited.svg', marker(C.orange,
  `<circle cx="39" cy="9" r="8" fill="${C.forest}" stroke="${C.cream}" stroke-width="2"/><path d="M35.2 9.2l2.6 2.6 4.8-5" fill="none" stroke="${C.cream}" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>`));

// ---------- 9. Tampons de ville ----------
const FONT = `${root}brand/node_modules/@fontsource/`;
const loadFont = (f) => opentype.parse(new Uint8Array(readFileSync(FONT + f)).buffer);
const inter = loadFont('inter/files/inter-latin-700-normal.woff');
const inter6 = loadFont('inter/files/inter-latin-600-normal.woff');
const fraunces = loadFont('fraunces/files/fraunces-latin-800-normal.woff');

// texte en courbe → chemins (top : lecture au-dessus du centre ; bottom : sous le centre)
function arcText(font, text, size, r, side, track, cx = 100, cy = 100) {
  const glyphs = [...text].map((ch) => ({ ch, adv: (font.getAdvanceWidth(ch, size) + track) }));
  const total = glyphs.reduce((s, g) => s + g.adv, 0) - track;
  let x = 0, out = '';
  for (const g of glyphs) {
    const a = side === 'top' ? -Math.PI / 2 - total / (2 * r) + (x + (g.adv - track) / 2) / r
                              : Math.PI / 2 + total / (2 * r) - (x + (g.adv - track) / 2) / r;
    const rot = ((side === 'top' ? a + Math.PI / 2 : a - Math.PI / 2) * 180) / Math.PI;
    const d = font.getPath(g.ch, -(g.adv - track) / 2, 0, size).toPathData(2);
    if (d) out += `<path transform="translate(${num(cx + r * Math.cos(a))} ${num(cy + r * Math.sin(a))}) rotate(${num(rot)})" d="${d}"/>`;
    x += g.adv;
  }
  return out;
}
const centerText = (font, text, size, cx, y, track = 0) => {
  let w = [...text].reduce((s, ch) => s + font.getAdvanceWidth(ch, size) + track, 0) - track, x = cx - w / 2, out = '';
  for (const ch of text) { out += font.getPath(ch, x, y, size).toPathData(2); x += font.getAdvanceWidth(ch, size) + track; }
  return `<path d="${out}"/>`;
};
// encre : bords irréguliers + manques aléatoires (déterministe via seed)
const INK = `<filter id="ink" x="-5%" y="-5%" width="110%" height="110%">
  <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="7" result="n"/>
  <feDisplacementMap in="SourceGraphic" in2="n" scale="1.4" result="d"/>
  <feTurbulence type="fractalNoise" baseFrequency="0.12" numOctaves="2" seed="3" result="m"/>
  <feColorMatrix in="m" type="matrix" values="0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 -10 7.4" result="holes"/>
  <feComposite in="d" in2="holes" operator="in"/>
</filter>`;
const stampFrame = (ink) =>
  `<circle cx="100" cy="100" r="93" fill="none" stroke="${ink}" stroke-width="6"/>` +
  `<circle cx="100" cy="100" r="62" fill="none" stroke="${ink}" stroke-width="1.6"/>` +
  `<circle cx="25" cy="100" r="3.2" fill="${ink}"/><circle cx="175" cy="100" r="3.2" fill="${ink}"/>` +
  wAt(62, 100, 92, ink);
// gabarit : <text> modifiable (police du site), placeholders {{CITY}} {{COUNTRY}} {{DATE}}
save('stamp-template.svg', svgDoc("-6 -6 212 212", `<defs>${INK}
  <path id="arcTop" d="M29 100a71 71 0 0 1 142 0"/><path id="arcBottom" d="M18 100a82 82 0 0 0 164 0"/></defs>
  <g filter="url(#ink)" fill="${C.forest}" transform="rotate(-6 100 100)">${stampFrame(C.forest)}
  <text font-family="'Inter', system-ui, sans-serif" font-weight="700" font-size="17" letter-spacing="3" text-anchor="middle"><textPath href="#arcTop" startOffset="50%">{{CITY}}</textPath></text>
  <text font-family="'Inter', system-ui, sans-serif" font-weight="700" font-size="13" letter-spacing="3" text-anchor="middle"><textPath href="#arcBottom" startOffset="50%" dominant-baseline="hanging">{{COUNTRY}}</textPath></text>
  <text x="100" y="132" font-family="'Inter', system-ui, sans-serif" font-weight="600" font-size="10" letter-spacing="1.5" text-anchor="middle">{{DATE}}</text></g>`, 'Tampon de ville'));
const stampCity = (city, country, date, ink) => svgDoc("-6 -6 212 212", `<defs>${INK}</defs>
  <g filter="url(#ink)" fill="${ink}" transform="rotate(-6 100 100)">${stampFrame(ink)}
  ${arcText(inter, city.toUpperCase(), 17, 71, 'top', 3)}${arcText(inter, country.toUpperCase(), 13, 82 - 13 * 0.7, 'bottom', 3)}
  ${centerText(inter6, date, 10, 100, 132, 1.5)}</g>`, `Tampon ${city}, ${country}`);
save('stamp-liege.svg', stampCity('Liège', 'Belgique', '20 · 12 · 2026', C.forest));

// ---------- 10. Image Open Graph 1200×630 ----------
const ogK = 470 / WM.w;
const og = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">
  <rect width="1200" height="630" fill="${C.cream}"/>
  <path fill="${C.forest}" fill-rule="evenodd" transform="translate(84 ${num(315 - (WM.h * ogK) / 2)}) scale(${num(ogK * 1e4) / 1e4})" d="${WM.d}"/>
  <rect x="610" y="150" width="3" height="330" rx="1.5" fill="${C.forest}" opacity=".18"/>
  <g fill="${C.espresso}">${centerText(fraunces, 'Find your next', 58, 885, 268)}${centerText(fraunces, 'favourite', 58, 885, 336)}${centerText(fraunces, 'coffee.', 58, 885, 404)}</g>
  <g fill="#AA4A16">${centerText(inter, 'wheres.coffee', 24, 885, 468, 0.5)}</g></svg>`;
writeFileSync(PUB + 'og-default.png', await sharp(Buffer.from(new Resvg(og).render().asPng())).png({ compressionLevel: 9 }).toBuffer());

// ---------- 11. Contrôles : petites tailles + contrastes ----------
const sizes = [16, 24, 32, 48];
const tiles = await Promise.all(sizes.map(async (s) => sharp(Buffer.from(new Resvg(favicon, { fitTo: { mode: 'width', value: s } }).render().asPng())).resize(s * 8, s * 8, { kernel: 'nearest' }).png().toBuffer()));
let x = 0;
const comp = tiles.map((t, i) => { const c = { input: t, left: x, top: 0 }; x += sizes[i] * 8 + 24; return c; });
await sharp({ create: { width: x, height: 48 * 8, channels: 3, background: '#ffffff' } }).composite(comp).png().toFile(`${CMP}favicon-sizes.png`);

const lum = (hex) => { const c = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4)); return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]; };
const ratio = (a, b) => { const [x1, x2] = [lum(a), lum(b)].sort((p, q) => q - p); return (x1 + 0.05) / (x2 + 0.05); };
for (const [a, b] of [['forest', 'cream'], ['espresso', 'cream'], ['orange', 'cream'], ['cream', 'orange'], ['orange', 'forest'], ['espresso', 'forest']])
  console.log(`contraste ${a}/${b} : ${ratio(C[a], C[b]).toFixed(2)}:1`);
console.log('assets → public/brand/');
