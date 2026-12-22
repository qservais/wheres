#!/usr/bin/env node
// Captures pour l'App Store et Google Play, prises en mode app (même suffixe d'User-Agent que la coque Capacitor).
// Usage, depuis la racine du dépôt : node mobile/store/captures.mjs
//   BASE_URL         site à capturer (défaut http://localhost:4321 : lancer `npm run dev` avant)
//   PASSPORT_COOKIE  valeur du cookie de session d'un compte de test, la même variable que tests/e2e ;
//                    sans elle, l'écran Passeport est sauté (les autres écrans sont publics)
//   CAFE_PATH        fiche café à capturer
import { mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const BASE_URL = (process.env.BASE_URL ?? 'http://localhost:4321').replace(/\/+$/, '');
const COOKIE = process.env.PASSPORT_COOKIE;
const CAFE_PATH = process.env.CAFE_PATH ?? '/fr/belgique/liege/utamu-coffee-n-pastries/';
const OUT = fileURLToPath(new URL('./captures/', import.meta.url));

// Tailles finales = viewport × deviceScaleFactor.
// iOS : 1320 × 2868, le format iPhone 6,9" demandé par App Store Connect.
// Android : 1080 × 1920 (9:16). Google Play refuse un côté long de plus de 2 fois le côté court : 412 × 915 ne passerait pas.
const DEVICES = {
  ios: {
    viewport: { width: 440, height: 956 }, deviceScaleFactor: 3,
    userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 WheresCoffeeApp/1.0 (ios)',
  },
  android: {
    viewport: { width: 360, height: 640 }, deviceScaleFactor: 3,
    userAgent: 'Mozilla/5.0 (Linux; Android 15; Pixel 9 Build/AP3A.241005.015; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.0.0 Mobile Safari/537.36 WheresCoffeeApp/1.0 (android)',
  },
};

// Le numéro du fichier suit cet ordre, même si un écran est sauté.
const SCREENS = [
  { name: 'accueil', path: '/fr/' },
  { name: 'explorer', path: '/fr/explore/' },
  { name: 'carte', path: '/fr/carte/', ready: '.maplibregl-canvas' },
  { name: 'fiche-cafe', path: CAFE_PATH },
  { name: 'passeport', path: '/fr/passport/', session: true },
  { name: 'boutique', path: '/fr/boutique/' },
];

const host = new URL(BASE_URL).hostname;
const skipped = [];
const failed = [];
const browser = await chromium.launch();
try {
  for (const [os, device] of Object.entries(DEVICES)) {
    await mkdir(`${OUT}${os}`, { recursive: true });
    const context = await browser.newContext({
      ...device, isMobile: true, hasTouch: true, locale: 'fr-BE', timezoneId: 'Europe/Brussels', reducedMotion: 'reduce',
      // Intro animée de l'accueil marquée « déjà vue », comme dans playwright.config.ts.
      storageState: { cookies: [], origins: [{ origin: BASE_URL, localStorage: [{ name: 'wc:intro:v1:seen', value: '1' }, { name: 'wc:intro:v1:last-shown', value: '9999999999999' }] }] },
    });
    // Même cookie que les tests e2e connectés (tests/e2e/passport-entries.spec.ts).
    if (COOKIE) await context.addCookies([{ name: '__Secure-better-auth.session_token', value: COOKIE, domain: host, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
    const page = await context.newPage();
    const want = { w: device.viewport.width * device.deviceScaleFactor, h: device.viewport.height * device.deviceScaleFactor };

    for (const [i, s] of SCREENS.entries()) {
      const file = `${os}/${String(i + 1).padStart(2, '0')}-${s.name}.png`;
      if (s.session && !COOKIE) { skipped.push(`${file} : PASSPORT_COOKIE absent`); continue; }
      try {
        const res = await page.goto(BASE_URL + s.path, { waitUntil: 'load' });
        if (!res?.ok()) throw new Error(`HTTP ${res?.status()}`);
        if (s.session && new URL(page.url()).pathname.includes('/connexion/')) { skipped.push(`${file} : session refusée (cookie périmé ?)`); continue; }
        const mode = await page.evaluate(() => document.documentElement.dataset.app ?? null);
        if (mode !== os) throw new Error(`mode app inactif (html[data-app] = ${mode}, attendu ${os})`);
        if (s.ready) await page.waitForSelector(s.ready);
        await page.waitForLoadState('networkidle').catch(() => {}); // tuiles et images ; on capture quand même si le réseau ne se tait pas
        await page.evaluate(() => document.fonts.ready);
        await page.waitForTimeout(s.ready ? 1500 : 400); // le temps que la carte peigne ses tuiles
        const png = await page.screenshot({ path: OUT + file });
        // Contrôle : les stores refusent une capture qui n'a pas exactement la taille attendue (largeur et hauteur dans l'en-tête IHDR).
        const w = png.readUInt32BE(16), h = png.readUInt32BE(20);
        if (w !== want.w || h !== want.h) throw new Error(`taille ${w} × ${h}, attendue ${want.w} × ${want.h}`);
        console.log(`ok  ${file}  ${w} × ${h}`);
      } catch (e) {
        failed.push(`${file} : ${e.message}`);
      }
    }
    await context.close();
  }
} finally {
  await browser.close();
}
for (const s of skipped) console.warn(`sauté  ${s}`);
for (const f of failed) console.error(`échec  ${f}`);
if (failed.length) process.exit(1);
