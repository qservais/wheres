// Captures et films du dossier de revue (issue 219). Serveur de dev lancé, base mise par `npx tsx scripts/demo-accueil.ts [--photos]`.
//   node docs/audit/accueil/outils/captures.mjs <dossier> images [largeurs] [webkit] [états séparés par des virgules]
//   node docs/audit/accueil/outils/captures.mjs <dossier> films [chromium|webkit] [noms]
// BASE_URL (http://localhost:4321 par défaut). Les images longues sont prises sans la barre du bas. ffmpeg, s'il existe, convertit les films en mp4.
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, statSync } from 'node:fs';
// PLAYWRIGHT : autre copie de Playwright à utiliser, si le navigateur installé n'est pas celui du projet.
const pw = await import(process.env.PLAYWRIGHT ?? '@playwright/test'), { chromium, webkit } = pw.default ?? pw;
const [dir, quoi = 'images', a1, a2, a3] = process.argv.slice(2), BASE = process.env.BASE_URL ?? 'http://localhost:4321', H = '2026-12-22T10:00:00Z';
mkdirSync(dir, { recursive: true });
const env = Object.fromEntries(readFileSync('.wrangler/e2e.env', 'utf8').split('\n').filter(Boolean).map((l) => { const i = l.indexOf('='); return [l.slice(0, i), l.slice(i + 1).replace(/^["']|["']$/g, '')]; }));
const dors = (ms) => new Promise((r) => setTimeout(r, ms)), safari = (quoi === 'images' ? a2 : a1) === 'webkit', b = await (safari ? webkit : chromium).launch();
const NAMUR = { latitude: 50.4629, longitude: 4.8662 };
const envie = (id) => async (p) => { await p.locator(`.id-gestes [data-on] [data-envie="${id}"]:visible`).first().click(); await dors(900); };
const autour = async (p) => { await p.locator('[data-nearby]:visible').first().click(); await dors(1600); };

async function ouvrir({ w, h, compte, bouge, video, zoom }) {
  const vue = { width: w, height: h };
  const x = await b.newContext({ viewport: vue, deviceScaleFactor: video ? 1 : w > 1000 ? 1.5 : 2, reducedMotion: bouge ? 'no-preference' : 'reduce', locale: 'fr-BE', timezoneId: 'Europe/Brussels', isMobile: w < 1000, hasTouch: w < 1000, geolocation: NAMUR, permissions: ['geolocation'], ...(video && { recordVideo: { dir: `${dir}/brut`, size: vue } }) });
  await x.addCookies([{ name: 'wc_maintenant', value: H, url: BASE }]);
  const jeton = compte && env[`${compte}_COOKIE`], nom = '__Secure-better-auth.session_token';
  if (jeton && !safari) await x.addCookies([{ name: nom, value: jeton, domain: new URL(BASE).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await x.addInitScript((z) => { localStorage.setItem('wc:mesure', JSON.stringify({ ok: false, at: Date.now() })); sessionStorage.setItem('wc:intro', '1'); if (z) document.addEventListener('DOMContentLoaded', () => { document.documentElement.style.fontSize = z; }); }, zoom);
  const p = await x.newPage();
  // Safari refuse un cookie « Secure » sur http://localhost : le jeton est ajouté à chaque requête.
  if (jeton && safari) await p.route((u) => u.origin === new URL(BASE).origin && /^\/(fr|api)\//.test(u.pathname), async (r) => { const pot = (await x.cookies(BASE)).map((c) => `${c.name}=${c.value}`); await r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: [...pot, `${nom}=${jeton}`].join('; ') } }) }); });
  await p.clock.setFixedTime(new Date(H));
  p.setDefaultTimeout(12_000);
  p.on('pageerror', (e) => console.log('ERREUR', e.message));
  return p;
}
const suite = async (liste, n, un) => { const q = [...liste]; await Promise.all(Array.from({ length: n }, async () => { while (q.length) await un(q.shift()); })); };

const ETATS = {
  invite: ['', '/fr/?ville=liege'], nouveau: ['YEAR_EMPTY', '/fr/'], dhab: ['DHAB', '/fr/'], different: ['DHAB', '/fr/', envie('different')], surprise: ['DHAB', '/fr/', envie('surprise')],
  carnet: ['CAISSE', '/fr/'], bon: ['BONS', '/fr/?ville=namur'], pres: ['BONS', '/fr/?ville=namur', autour], namur: ['', '/fr/?ville=namur'], maastricht: ['', '/fr/?ville=maastricht'], 'port-exemple': ['', '/fr/?ville=port-exemple'],
  explorer: ['DHAB', '/fr/explore/?ville=liege'], selection: ['', '/fr/belgique/liege/selections/demo-une/'], 'tres-grand-texte': ['DHAB', '/fr/', null, '200%'],
  'hors-ligne': ['DHAB', '/fr/', async (p) => { await p.context().setOffline(true); await dors(900); }],
};
if (quoi === 'images') {
  const noms = a3 ? a3.split(',') : Object.keys(ETATS), jobs = (a1 ?? '390,1280').split(',').map(Number).flatMap((w) => noms.map((n) => [w, n]));
  await suite(jobs, 3, async ([w, n]) => {
    const [compte, url, geste, zoom] = ETATS[n], h = { 320: 568, 375: 667, 390: 844, 430: 932, 768: 1024 }[w] ?? 800, p = await ouvrir({ w, h, compte, zoom });
    try {
      const r = await p.goto(BASE + url, { waitUntil: 'load', timeout: 60_000 });
      await dors(900);
      await p.evaluate(async () => { for (let y = 0; y < document.body.scrollHeight; y += 500) { scrollTo(0, y); await new Promise((f) => setTimeout(f, 60)); } scrollTo(0, 0); });
      await dors(400);
      await geste?.(p);
      await p.screenshot({ path: `${dir}/${n}-${w}.png` });
      await p.evaluate(() => { for (const e of document.querySelectorAll('.dock')) e.style.visibility = 'hidden'; });
      await p.screenshot({ path: `${dir}/${n}-${w}-long.png`, fullPage: true });
      console.log(n, w, r.status());
    } catch (e) { console.log(n, w, 'ECHEC', e.message.slice(0, 200)); }
    await p.context().close();
  });
}

const glisse = async (p, de, a, ms) => { const n = Math.round(ms / 40); for (let i = 1; i <= n; i++) { await p.evaluate((y) => scrollTo(0, y), de + (a - de) * i / n); await dors(40); } };
const FILMS = {
  '01-changer-didee': [390, 844, 'DHAB', '/fr/', async (p) => { for (const e of ['different', 'surprise', 'dhab']) { await envie(e)(p); await dors(900); } }],
  '02-changer-didee-anime-reduit': [390, 844, 'DHAB', '/fr/', async (p) => { for (const e of ['different', 'surprise', 'dhab']) { await envie(e)(p); await dors(700); } }, false],
  '03-changer-didee-ordinateur': [1280, 800, 'DHAB', '/fr/', async (p) => { for (const e of ['different', 'surprise']) { await envie(e)(p); await dors(900); } }],
  '04-barre-et-grain-petit-ecran': [375, 667, 'DHAB', '/fr/', async (p) => { const y = await p.evaluate(() => document.documentElement.scrollHeight - innerHeight); for (let v = 0; v < y; v += y / 7) { await glisse(p, v, Math.min(y, v + y / 7), 700); await dors(800); } await glisse(p, y, y - 500, 500); await dors(900); }],
  '05-premier-tampon-invite': [390, 844, '', '/fr/?ville=liege', async (p) => { await glisse(p, 0, 420, 900); await dors(700); await p.locator('[data-tamponner]:visible').click(); await dors(2600); }],
  '06-a-deux-pas': [390, 844, 'BONS', '/fr/?ville=namur', async (p) => { await autour(p); await dors(1600); }],
  '07-hors-ligne-et-retour': [390, 844, 'DHAB', '/fr/', async (p) => { await p.context().setOffline(true); await dors(1600); await p.locator('.voir-nom:visible').first().click(); await dors(1800); await p.context().setOffline(false); await dors(1600); }],
  '08-selection-et-retour': [390, 844, '', '/fr/?ville=liege', async (p) => { const y = await p.locator('a[href*="/selections/"]:visible').first().evaluate((e) => e.getBoundingClientRect().top + scrollY - 500); await glisse(p, 0, y, 1200); await dors(700); await p.locator('a[href*="/selections/"]:visible').last().click(); await dors(2200); await p.goBack(); await dors(1800); }],
  '09-changer-de-ville': [390, 844, '', '/fr/?ville=liege', async (p) => { for (const v of ['Namur', 'Port-Exemple', 'Liège']) { await p.locator('button[popovertarget=villes]:visible').first().click(); await dors(1000); await p.locator('#villes a', { hasText: v }).first().click(); await dors(2200); } }],
  '10-explorer-retrouver-mon-idee': [390, 844, 'DHAB', '/fr/', async (p) => { await p.locator('main a', { hasText: 'Explorer Liège' }).first().click(); await dors(2200); await p.locator('[data-dhab-retour]:visible').click(); await dors(1800); }],
};
if (quoi === 'films') {
  mkdirSync(`${dir}/brut`, { recursive: true });
  const ff = [process.env.FFMPEG, '/usr/bin/ffmpeg', '/opt/homebrew/bin/ffmpeg', '/usr/local/bin/ffmpeg'].find((f) => f && existsSync(f));
  await suite(Object.entries(FILMS).filter(([n]) => !a2 || a2.split(',').some((x) => n.startsWith(x))), 2, async ([n, [w, h, compte, url, geste, bouge = true]]) => {
    const t0 = Date.now(), p = await ouvrir({ w, h, compte, bouge, video: true }), v = p.video();
    let debut = 0;
    try { await p.goto(BASE + url, { waitUntil: 'load', timeout: 60_000 }); await dors(1600); debut = (Date.now() - t0) / 1000 - 1; await geste(p); } catch (e) { console.log(n, 'ECHEC', e.message.slice(0, 200)); }
    await p.context().close();
    const brut = await v.path(), mp4 = `${dir}/${n}${safari ? '-safari' : ''}.mp4`;
    if (ff) execFileSync(ff, ['-y', '-loglevel', 'error', '-ss', debut.toFixed(1), '-i', brut, '-c:v', 'libx264', '-crf', '21', '-pix_fmt', 'yuv420p', '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', '-movflags', '+faststart', mp4]);
    console.log(n, ff ? `${Math.round(statSync(mp4).size / 1024)} Ko` : brut);
  });
}
await b.close();
