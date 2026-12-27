#!/usr/bin/env node
// Test de fumée Android (CI, émulateur). L'APK release est installé ; ce script le pilote par adb et prouve :
// 1. Explorer et la fiche sont natifs (aucune webview dans l'arbre d'accessibilité), le retour ramène à la liste au même endroit ;
// 2. un App Link ouvre la fiche native sans empiler ; filtres, fiche et position survivent à la mort du processus ;
// 3. une destination web (Passeport) n'a qu'une barre, celle du site, et la webview y est comme avant : site chargé, mode app posé,
//    pont Capacitor injecté sur une page distante (protocole DevTools, ouvert par WC_FUMEE=1) ;
// 4. avec `wc_native_explorer` à faux (extra d'intent, build debug seulement), l'app démarre comme avant.
// Il garde des captures (fumee-android-*.png) et des temps lus dans logcat (WCPerf, ActivityTaskManager).
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';

const APP = 'coffee.wheres.app', MAIN = `${APP}/.MainActivity`;
const DEBUG_APK = process.argv[2]; // sans lui, l'étape 4 est sautée
const adb = (...args) => execFileSync('adb', args, { encoding: 'utf8', maxBuffer: 64e6 });
const sh = (cmd) => adb('shell', cmd);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const shot = (name) => writeFileSync(`fumee-android-${name}.png`, execFileSync('adb', ['exec-out', 'screencap', '-p'], { maxBuffer: 64e6 }));
const log = (...a) => console.log('[fumée]', ...a);

/** L'écran, tel que TalkBack le lit : une ligne par nœud. Compose y expose ses testTag comme resource-id (NativeRoot.kt). */
async function ui() {
  for (let i = 0; i < 20; i++) {
    try {
      sh('uiautomator dump /sdcard/ui.xml >/dev/null 2>&1');
      const xml = adb('exec-out', 'cat', '/sdcard/ui.xml');
      // « Pixel Launcher ne répond pas » : l'émulateur sans carte graphique traîne. On attend, comme le ferait la personne, et on relit.
      const anr = xml.match(/<node [^>]*resource-id="android:id\/aerr_wait"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/);
      if (anr) { sh(`input tap ${(+anr[1] + +anr[3]) / 2} ${(+anr[2] + +anr[4]) / 2}`); await sleep(2000); continue; }
      if (xml.includes('<hierarchy')) {
        return [...xml.matchAll(/<node [^>]*>/g)].map(([n]) => {
          const at = (k) => (n.match(new RegExp(` ${k}="([^"]*)"`))?.[1] ?? '').replaceAll('&amp;', '&').replaceAll('&apos;', "'").replaceAll('&#8217;', '’');
          const [x1, y1, x2, y2] = (at('bounds').match(/\d+/g) ?? [0, 0, 0, 0]).map(Number);
          return { text: at('text'), desc: at('content-desc'), id: at('resource-id'), cls: at('class'), checked: at('checked') === 'true', x: (x1 + x2) / 2, y: (y1 + y2) / 2, top: y1 };
        });
      }
    } catch { /* l'écran bouge encore : nouvel essai */ }
    await sleep(1000);
  }
  throw new Error('uiautomator ne rend pas l’écran');
}
const has = (nodes, id) => nodes.some((n) => n.id === id);
const webview = (nodes) => nodes.some((n) => n.cls === 'android.webkit.WebView');
const rows = (nodes) => nodes.filter((n) => n.id === 'wc-row');
async function until(why, test, seconds = 60, quiet = false) {
  let nodes;
  for (let i = 0; i < seconds; i++) {
    nodes = await ui();
    if (test(nodes)) return nodes;
    await sleep(1000);
  }
  if (quiet) throw new Error(why);
  shot('echec');
  console.log(nodes.filter((n) => n.text || n.desc || n.id).map((n) => `${n.cls.split('.').pop()} #${n.id} « ${n.text || n.desc} »`).join('\n'));
  throw new Error(`attendu en vain : ${why}`);
}
const tap = (n) => sh(`input tap ${Math.round(n.x)} ${Math.round(n.y)}`);
const back = () => sh('input keyevent 4');
/** Retour du système, puis l'écran attendu. Si rien n'a bougé (la touche a refermé une fenêtre de l'émulateur), une seconde pression. */
async function backTo(why, test, seconds = 30) {
  back();
  try { return await until(why, test, 8, true); } catch { log(`retour sans effet (${why}) : nouvelle pression`); back(); }
  return until(why, test, seconds);
}
const launch = (extra = '') => sh(`am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n ${MAIN} ${extra}`);
const open = (url) => sh(`am start -W -a android.intent.action.VIEW -d '${url}' ${APP}`);
const pid = () => sh(`pidof ${APP} || true`).trim();

// ---- La webview, par DevTools

const CHECK = `JSON.stringify({
  url: location.href,
  app: document.documentElement.dataset.app ?? null,
  natif: !!window.Capacitor?.isNativePlatform?.(),
  plugins: ['App', 'Haptics', 'Share', 'SplashScreen', 'StatusBar', 'LocalNotifications'].filter((p) => !window.Capacitor?.Plugins?.[p]),
  piedVisible: !!document.querySelector('.app-footer:not(.compact)')?.checkVisibility?.(),
  barre: !!document.querySelector('[data-tabbar]')?.checkVisibility?.(),
  visible: document.visibilityState,
})`;

let horsLigne = 0; // nombre de fois où l'app a montré sa page hors ligne (réseau de l'émulateur pas encore prêt au lancement)
async function evaluate(expression = CHECK, awaitPromise = false) {
  const pages = (await (await fetch('http://127.0.0.1:9222/json')).json()).filter((p) => p.type === 'page');
  const page = pages.find((p) => p.url.includes('wheres.coffee')) ?? pages[0];
  if (!page) throw new Error('aucune page dans la webview');
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((ok, ko) => { ws.onopen = ok; ws.onerror = () => ko(new Error('WebSocket DevTools refusé')); });
  const call = (method, params) => new Promise((ok) => { ws.onmessage = (m) => ok(JSON.parse(m.data)); ws.send(JSON.stringify({ id: 1, method, params })); });
  try {
    if (!page.url.includes('wheres.coffee')) {
      // Page hors ligne : on fait ce que ferait la personne, toucher « Réessayer ».
      horsLigne++;
      await call('Runtime.evaluate', { expression: "document.getElementById('retry')?.click()" });
      throw new Error(`page hors ligne affichée (${page.url}), nouvel essai`);
    }
    const { result: r } = await call('Runtime.evaluate', { expression, returnByValue: true, awaitPromise });
    return JSON.parse(r.result.value);
  } finally { ws.close(); }
}

/** Le contrôle de toujours, sur la page que la webview affiche : site chargé, mode app, pont Capacitor, une barre (celle du site). */
async function checkWeb(why, path) {
  adb('forward', '--remove-all');
  adb('forward', 'tcp:9222', `localabstract:webview_devtools_remote_${pid()}`);
  // La page distante peut mettre quelques secondes à arriver sur un émulateur sans accélération graphique.
  let state, error;
  for (let i = 0; i < 20; i++) {
    try { state = await evaluate(); if (state.app && state.barre && (!path || new URL(state.url).pathname.startsWith(path))) break; } catch (e) { error = e; }
    await sleep(3000);
  }
  log(why, state ?? String(error));
  assert.ok(state, `webview injoignable : ${error}`);
  assert.equal(new URL(state.url).hostname, 'wheres.coffee');
  if (path) assert.ok(new URL(state.url).pathname.startsWith(path), `${why} : la webview est sur ${state.url}, pas sur ${path}`);
  assert.equal(state.app, 'android', 'mode app non posé (User-Agent ?)');
  assert.equal(state.natif, true, 'pont Capacitor absent sur la page distante');
  assert.deepEqual(state.plugins, [], 'plugins natifs manquants');
  assert.equal(state.piedVisible, false, 'le pied de page web est visible dans l’app');
  assert.equal(state.barre, true, 'barre de navigation du site invisible');
  return state;
}

// ---- Les temps

/**
 * « tap +12345 » puis « fiche-ready +12400 » (Perf, guide/Store.kt) : millisecondes depuis le démarrage du téléphone. Un build publié
 * n'écrit aucun repère, et aucun ne nomme un café : la mesure se fait sur le build debug, chaque `tap` avec le `fiche-ready` qui le suit.
 */
function perf() {
  const marks = [...adb('logcat', '-d', '-s', 'WCPerf:I').matchAll(/WCPerf\s*:\s*(\S+) \+(\d+)/g)].map(([, name, t]) => ({ name, t: Number(t) }));
  const out = [];
  marks.forEach((m, i) => { if (m.name === 'tap' && marks[i + 1]?.name === 'fiche-ready') out.push(marks[i + 1].t - m.t); });
  return out;
}
/** L'état de la page du site, même quand la webview est hors écran. */
async function webNow(why, expression) {
  adb('forward', '--remove-all');
  adb('forward', 'tcp:9222', `localabstract:webview_devtools_remote_${pid()}`);
  for (let i = 0; i < 10; i++) { try { const v = await evaluate(`JSON.stringify(${expression})`); log(why, v); return v; } catch { await sleep(3000); } }
  log(why, 'webview injoignable');
  return null;
}
const drawn = () => [...adb('logcat', '-d', '-s', 'ActivityTaskManager:I').matchAll(/(Displayed|Fully drawn) coffee\.wheres\.app\/\.MainActivity[^:]*: \+(\S+)/g)].map(([, what, t]) => `${what} +${t}`);

// ---- Le parcours

const list = (await (await fetch('https://wheres.coffee/api/cafes.json?city=liege')).json()).cafes;
const linked = list.find((c) => c.photo && c.hours.length) ?? list[0];
const link = `https://wheres.coffee/fr/${linked.countrySlug}/${linked.citySlug}/${linked.slug}/`;
log(`${list.length} cafés dans le contrat ; fiche de test : ${link}`);
// Pour les vues de la fiche : un café dont le contrat donne une carte, un quartier et un attribut que l'app sait filtrer.
const ENVIES = { specialty: 'Café de spécialité', torrefaction: 'Torréfie sur place', matcha: 'Matcha', brunch: 'Brunch', patisserie: 'Pâtisserie', terrasse: 'Terrasse', teletravail: 'Wi-Fi annoncé', filtre: 'Café filtre', chiens: 'Chiens admis' };
let rich;
for (const c of list.slice(0, 20)) {
  const d = (await (await fetch(`https://wheres.coffee/api/cafes/${c.citySlug}/${c.slug}.json`)).json()).cafe;
  const tag = d?.tags?.find((t) => ENVIES[t.tag]);
  if (d?.status === 'published' && d.quartier && tag && d.menu?.sections?.some((x) => x.items?.length)) { rich = { ...d, attr: tag.label ?? ENVIES[tag.tag], prix: d.menu.priced ? 'Les prix' : 'Au menu' }; break; }
}
log(rich ? `fiche à onglets : ${rich.slug} (${rich.prix}, attribut « ${rich.attr} », quartier « ${rich.quartier} »)` : 'aucun café avec carte, attribut et quartier dans les vingt premiers');

// 1. Lancement à froid : Explorer natif, sans webview à l'écran.
sh('settings put global hide_error_dialogs 1'); // pas de fenêtre « le lanceur ne répond pas » par-dessus l'app
await sleep(20000); // l'émulateur finit de démarrer (lanceur, réseau)
adb('logcat', '-c');
log(launch().trim().split('\n').filter((l) => /Status|LaunchState|TotalTime|WaitTime/.test(l)).join(' | '));
// Le réseau de l'émulateur n'est pas toujours prêt au lancement : l'app dit alors que la liste manque, et réessaie seule.
let nodes = await until('Explorer natif', (n) => has(n, 'wc-explore') && has(n, 'wc-native-bar'));
if (!rows(nodes).length) { await sleep(1500); shot('0-sans-reseau'); log('liste pas encore reçue :', nodes.filter((n) => n.text).map((n) => n.text).join(' | ')); }
nodes = await until('les lignes d’Explorer', (n) => rows(n).length >= 3, 90);
await sleep(3000); // les vignettes
shot('1-explorer');
nodes = await ui();
assert.equal(webview(nodes), false, 'une webview est à l’écran sous Explorer');
assert.ok(nodes.some((n) => /cafés à Liège/.test(n.text)), 'le compte des cafés manque');
assert.ok(!nodes.some((n) => n.checked), 'un filtre est présélectionné');
log('Explorer natif :', rows(nodes).length, 'lignes visibles, aucune webview dans l’arbre');
assert.equal(adb('logcat', '-d', '-s', 'WCPerf:I').includes('WCPerf'), false, 'le build release écrit des repères dans logcat');
// La webview cachée part d'Explorer, pas de l'accueil : le guide de première ouverture du site ne s'y prépare pas.
const hidden = await webNow('webview cachée au premier lancement', `{ url: location.href, guide: !!document.querySelector('dialog[data-guide]')?.open, visible: document.visibilityState }`);
if (hidden) assert.equal(new URL(hidden.url).pathname, '/fr/explore/', 'la webview cachée ne part pas d’Explorer');

// Recherche : le clavier s'ouvre, la barre native s'efface, la liste se filtre.
tap(nodes.find((n) => n.id === 'wc-search'));
await sleep(1500);
sh('input text matcha');
nodes = await until('liste filtrée par la recherche', (n) => n.some((x) => / sur \d+$/.test(x.text)), 20);
await sleep(1000);
shot('1b-recherche-clavier');
assert.equal(has(nodes, 'wc-native-bar'), false, 'la barre native reste affichée pendant la saisie');
log('recherche « matcha » :', nodes.find((n) => / sur \d+$/.test(n.text)).text, '; barre native masquée pendant la saisie');
sh('input keyevent 4'); // referme le clavier
await sleep(1200);
nodes = await ui();
tap(nodes.find((n) => n.desc === 'Effacer la recherche'));
nodes = await until('recherche effacée, barre revenue', (n) => n.some((x) => /cafés à Liège/.test(x.text)) && has(n, 'wc-native-bar'), 20);

// Tampon central : la feuille du site ; au retour, elle ne reste pas ouverte dans la webview cachée.
tap(nodes.find((n) => n.desc === 'Enregistrer un passage'));
await until('le site pour le tampon central', (n) => webview(n) && !has(n, 'wc-native-bar'));
await sleep(2500);
shot('1c-tampon-central');
await webNow('tampon central', `{ url: location.href, guide: !!document.querySelector('dialog[data-guide]')?.open, feuilles: document.querySelectorAll(':popover-open').length }`);
await backTo('retour du tampon central', (n) => has(n, 'wc-explore') && !webview(n), 20);
await sleep(800);
const after = await webNow('après le retour du tampon central', `{ feuilles: document.querySelectorAll(':popover-open').length }`);
if (after) assert.equal(after.feuilles, 0, 'la feuille du tampon est restée ouverte dans la webview cachée');

// Lancements à froid répétés, liste déjà gardée sur disque : les temps que le système mesure.
for (let i = 0; i < 3; i++) {
  sh(`am force-stop ${APP}`);
  adb('logcat', '-c');
  const total = launch().match(/TotalTime: (\d+)/)?.[1];
  await until('Explorer au relancement', (n) => rows(n).length >= 3, 30);
  await sleep(1500);
  log(`lancement à froid ${i + 1} : TotalTime ${total} ms ; ${drawn().join(' ; ')}`);
}

// 2. Toucher une ligne : la fiche native.
nodes = await ui();
const first = rows(nodes)[1] ?? rows(nodes)[0];
tap(first);
await until('fiche native', (n) => has(n, 'wc-fiche') && n.some((x) => x.text === 'Tamponner'));
await sleep(3500); // détail et photo
shot('2-fiche');
nodes = await ui();
assert.equal(webview(nodes), false, 'une webview est à l’écran sous la fiche');
sh('input swipe 500 1700 500 500 400');
await sleep(1500);
shot('3-fiche-suite');

// 3. Retour : Explorer, au même endroit.
nodes = await backTo('retour à Explorer', (n) => !has(n, 'wc-fiche') && rows(n).length >= 3);
await sleep(600);
shot('4-retour');

// 4. Filtre, défilement, fiche, puis mort du processus en arrière-plan : tout revient.
// Quartiers : un seul à la fois. On en touche un, puis un autre : seul le second reste coché.
const boxes = nodes.filter((n) => n.cls === 'android.widget.CheckBox');
log('pastilles :', boxes.map((n) => n.text).join(' | '));
const chip = boxes.find((n) => n.text === 'Centre') ?? boxes[0];
const other = boxes.find((n) => n !== chip && n.top === chip.top);
assert.ok(chip && other, 'pas deux pastilles de quartier à l’écran');
tap(other); await sleep(800);
tap(chip); await sleep(1000);
nodes = await ui();
assert.deepEqual(nodes.filter((n) => n.checked).map((n) => n.text), [chip.text], 'plus d’un quartier coché, ou aucun');
shot('4b-quartiers');
sh('input swipe 500 1500 500 900 500');
await sleep(1500);
nodes = await ui();
const before = rows(nodes).map((n) => Math.round(n.top));
// Les textes de la liste, sans ceux de la barre (repliée avant, rouverte après une recréation).
const names = (n) => n.filter((x) => x.cls.endsWith('TextView') && x.text && !['Explorer', 'Carte', 'Passeport', 'Moi'].includes(x.text)).map((x) => x.text).join(' | ');
const seen = names(nodes);
shot('5-filtre-et-defilement');
tap(rows(nodes).at(-2) ?? rows(nodes)[0]);
await until('fiche avant la mise en veille', (n) => has(n, 'wc-fiche'));
sh('input keyevent 3');
await sleep(2500);
sh(`am kill ${APP}`);
await sleep(1500);
const killed = pid() === '';
assert.ok(killed, 'am kill n’a pas tué le processus : la restauration après la mort du processus n’est pas prouvée');
log('processus tué en arrière-plan par le système (am kill)');
launch();
await until('la fiche revient après la mort du processus', (n) => has(n, 'wc-fiche'));
await sleep(2500);
shot('6-fiche-apres-mort-du-processus');
nodes = await backTo('Explorer après la mort du processus', (n) => !has(n, 'wc-fiche') && rows(n).length >= 1);
await sleep(1500);
shot('7-explorer-restaure');
nodes = await ui();
if (killed) {
  assert.deepEqual(rows(nodes).map((n) => Math.round(n.top)), before, 'la liste n’a pas retrouvé sa position');
  assert.equal(names(nodes), seen, 'la liste restaurée ne montre pas les mêmes lignes');
}
// La pastille du filtre est plus haut dans la liste : on remonte pour la lire, puis on la décoche.
sh('input swipe 500 900 500 1900 300');
await sleep(1500);
nodes = await ui();
if (chip) {
  const again = nodes.find((n) => n.text === chip.text && n.cls === 'android.view.View') ?? nodes.find((n) => n.text === chip.text);
  if (killed) assert.ok(nodes.some((n) => n.checked), `le filtre « ${chip.text} » n’est pas revenu coché`);
  if (again) { tap(again); await sleep(800); }
}
if (killed) log('après la mort du processus : filtre, fiche et position retrouvés');

// 5. App Link : la fiche native, sans empiler.
open(link);
await until('fiche ouverte par un lien', (n) => has(n, 'wc-fiche') && n.some((x) => x.text === 'Tamponner'));
open(link);
await sleep(3000);
shot('8-fiche-par-lien');
nodes = await ui();
assert.equal(webview(nodes), false, 'le lien a ouvert la fiche du site, pas la fiche native');
back(); // une seule pression, sans rattrapage : deux fiches empilées feraient échouer ici
await until('un seul retour suffit après deux liens', (n) => !has(n, 'wc-fiche') && has(n, 'wc-explore'), 15);
// Un lien qui n'est pas du site ne fait rien bouger (l'intent explicite passe le filtre du manifeste).
sh(`am start -W -a android.intent.action.VIEW -d 'https://exemple.org/fr/belgique/liege/${linked.slug}/' -n ${MAIN}`);
await sleep(2500);
nodes = await ui();
assert.ok(has(nodes, 'wc-explore') && !has(nodes, 'wc-fiche') && !webview(nodes), 'un lien étranger a changé d’écran');

// 5b. Lot 1c : vues de la fiche, listes filtrées, signet d'un invité, tampon central, barre du haut. Aucun POST, aucune session.
if (rich) {
  const richLink = `https://wheres.coffee/fr/${rich.countrySlug}/${rich.citySlug}/${rich.slug}/`, richPath = new URL(richLink).pathname;
  const text = (n, t) => n.find((x) => x.text === t);
  const up = async () => { for (let i = 0; i < 4; i++) sh('input swipe 540 700 540 2000 200'); await sleep(1200); };
  open(richLink);
  nodes = await until('fiche avec ses vues', (n) => has(n, 'wc-fiche') && has(n, 'wc-vues') && text(n, 'Infos') && text(n, rich.prix), 40);
  await sleep(3000);
  shot('20-fiche-onglets');
  assert.ok(!text(nodes, 'Journal'), 'onglet Journal proposé à un invité');
  assert.ok(has(nodes, 'wc-coeur') && has(nodes, 'wc-signet'), 'cœur ou signet absent du haut de la fiche');
  assert.equal(has(nodes, 'wc-barre-opaque'), false, 'barre opaque alors que la photo est en haut');

  // Un attribut : la liste de ses cafés, une autre fiche, et retour pas à pas à la fiche, au même endroit.
  sh('input swipe 540 1700 540 1100 400');
  nodes = await until('pastille de l’attribut à l’écran', (n) => text(n, rich.attr), 15);
  const avant = names(nodes);
  tap(text(nodes, rich.attr));
  nodes = await until('liste filtrée par l’attribut', (n) => has(n, 'wc-liste') && text(n, rich.attr.toUpperCase()) && rows(n).length >= 1, 20);
  await sleep(1500);
  shot('21-liste-attribut');
  tap(rows(nodes).at(-1));
  await until('autre fiche depuis la liste', (n) => has(n, 'wc-fiche') && !has(n, 'wc-liste') && text(n, 'Tamponner'), 20);
  await backTo('retour à la liste filtrée', (n) => has(n, 'wc-liste') && text(n, rich.attr.toUpperCase()), 20);
  await backTo('retour à la fiche de départ', (n) => has(n, 'wc-fiche') && !has(n, 'wc-liste') && text(n, rich.attr), 20);
  await sleep(1200);
  nodes = await ui();
  assert.equal(names(nodes), avant, 'la fiche n’a pas retrouvé sa position après la liste filtrée');
  shot('22-retour-fiche-meme-position');

  // « Les prix », à une touche. Le quartier du bandeau mène à sa liste ; au retour, la vue choisie est toujours là.
  await up();
  nodes = await ui();
  tap(text(nodes, rich.prix));
  nodes = await until('la vue des prix', (n) => text(n, rich.prix.toUpperCase()), 15);
  await sleep(800);
  shot('23-prix');
  tap(nodes.find((n) => n.id === 'wc-quartier'));
  nodes = await until('liste du quartier', (n) => has(n, 'wc-liste') && text(n, rich.quartier.toUpperCase()), 20);
  await sleep(1500);
  shot('24-liste-quartier');
  await backTo('retour à la fiche, vue des prix gardée', (n) => has(n, 'wc-fiche') && !has(n, 'wc-liste') && text(n, rich.prix.toUpperCase()), 20);

  // On défile : la photo passée, la barre du haut est opaque et porte le nom du café.
  sh('input swipe 540 1800 540 500 400');
  nodes = await until('barre opaque au défilement', (n) => has(n, 'wc-barre-opaque'), 15);
  await sleep(1000);
  shot('25-barre-opaque');
  const prixAvant = names(nodes);
  // Mort du processus : la pile, la vue et la position reviennent.
  sh('input keyevent 3');
  await sleep(2500);
  sh(`am kill ${APP}`);
  await sleep(1500);
  assert.equal(pid(), '', 'am kill n’a pas tué le processus (vues de la fiche)');
  launch();
  await until('la fiche revient sur les prix', (n) => has(n, 'wc-fiche') && has(n, 'wc-barre-opaque'), 40);
  await sleep(2500);
  nodes = await ui();
  assert.equal(names(nodes), prixAvant, 'vue ou position perdues après la mort du processus');
  shot('26-prix-apres-mort-du-processus');

  // Signet d'un invité : la connexion du site (aucune écriture), puis retour à la fiche.
  await up();
  // Garde-fou : ce script ne doit jamais pouvoir écrire en production. Le signet n'est touché que si le site lui-même répond, à l'instant,
  // qu'aucune session n'est ouverte (lecture réelle de /api/favorites/). Sinon on s'arrête là, sans toucher.
  adb('forward', '--remove-all');
  adb('forward', 'tcp:9222', `localabstract:webview_devtools_remote_${pid()}`);
  const session = await evaluate(`fetch('/api/favorites/?ids=x', { headers: { accept: 'application/json' } }).then((r) => r.json()).then((j) => JSON.stringify({ signedIn: j.signedIn }))`, true);
  log('avant le signet, /api/favorites/ répond', session);
  assert.strictEqual(session.signedIn, false, 'une session est ouverte (ou le site ne dit pas le contraire) : le signet n’est pas touché');
  nodes = await ui();
  tap(nodes.find((n) => n.id === 'wc-signet'));
  await until('la connexion du site', (n) => webview(n) && !has(n, 'wc-native-bar'), 30);
  let login;
  for (let i = 0; i < 10 && !(login?.url ?? '').includes('/fr/connexion/'); i++) { login = await webNow('signet sans session', `{ url: location.href }`); await sleep(1500); }
  assert.ok(new URL(login.url).pathname.startsWith('/fr/connexion/') && new URL(login.url).searchParams.get('next') === richPath, `le signet d’un invité n’a pas mené à la connexion : ${login.url}`);
  await sleep(1500);
  shot('27-signet-invite-connexion');
  await backTo('retour de la connexion à la fiche', (n) => has(n, 'wc-fiche') && !webview(n) && has(n, 'wc-signet'), 20);
  shot('28-retour-de-la-connexion');

  // Tampon central depuis la fiche : le tampon de ce café, pas le sélecteur général.
  nodes = await ui();
  tap(nodes.find((n) => n.desc === 'Enregistrer un passage'));
  await until('le tampon de ce café', (n) => webview(n) && !has(n, 'wc-native-bar'), 30);
  const central = await checkWeb('tampon central depuis la fiche', richPath);
  assert.ok(central.url.includes('tampon=1'), `le tampon central n’a pas ouvert le tampon du café : ${central.url}`);
  await sleep(2000);
  shot('29-tampon-central-depuis-la-fiche');
  await backTo('retour du tampon central à la fiche', (n) => has(n, 'wc-fiche') && !webview(n), 20);
  back();
  await until('Explorer après le lot 1c', (n) => has(n, 'wc-explore') && !has(n, 'wc-fiche'), 20);
}

// 6. Passeport : le site, une seule barre.
tap(nodes.find((n) => n.text === 'Passeport'));
nodes = await until('le site à l’écran, sans barre native', (n) => webview(n) && !has(n, 'wc-native-bar') && !has(n, 'wc-explore'));
await checkWeb('Passeport', '/fr/passport/');
await sleep(2500);
shot('9-passeport-web');
log(`page hors ligne vue ${horsLigne} fois`);
// Le grain du site mène à Explorer : le lien est intercepté dans la webview et rend la main à l'écran natif.
assert.equal(await evaluate(`JSON.stringify((() => { const a = document.querySelector('[data-tabbar] a[href="/fr/explore/"]'); a?.click(); return !!a; })())`), true, 'pas de lien Explorer dans le grain du site');
await until('Explorer natif depuis le grain du site', (n) => has(n, 'wc-explore') && has(n, 'wc-native-bar') && !webview(n), 20);
log('lien Explorer du site : écran natif');
nodes = await ui();
tap(nodes.find((n) => n.text === 'Passeport'));
await until('le site à nouveau', (n) => webview(n) && !has(n, 'wc-native-bar'));
await backTo('retour du site vers Explorer', (n) => has(n, 'wc-explore') && has(n, 'wc-native-bar') && !webview(n), 20);
shot('10-retour-du-site');

// 7. « Tamponner » : la fiche du site, puis retour à la fiche native.
open(link);
nodes = await until('fiche avant le tampon', (n) => has(n, 'wc-fiche') && n.some((x) => x.text === 'Tamponner'));
tap(nodes.find((n) => n.text === 'Tamponner'));
await until('le tampon du site', (n) => webview(n) && !has(n, 'wc-native-bar'));
const stamp = await checkWeb('Tamponner', new URL(link).pathname);
assert.ok(stamp.url.includes('tampon=1') || new URL(stamp.url).pathname === new URL(link).pathname, 'le tampon n’est pas sur la fiche du café');
await sleep(2000);
shot('11-tamponner-web');
await backTo('retour du tampon vers la fiche native', (n) => has(n, 'wc-fiche') && !webview(n), 20);
shot('12-retour-du-tampon');


// 8. Retour arrière : wc_native_explorer à faux. L'extra n'est lu que par un build débogable : d'abord prouver que le release l'ignore.
sh(`am force-stop ${APP}`);
sh(`am start -W -n ${MAIN} --ez wc_native_explorer false`);
await until('le build release ignore l’extra', (n) => has(n, 'wc-explore'), 30);
if (DEBUG_APK) {
  // Build debug, non optimisé, sur un émulateur chargé : une fenêtre « ne répond pas » se referme par « Attendre » (ui), au lieu de tuer l'app.
  sh('settings put global hide_error_dialogs 0');
  adb('install', '-r', '-d', DEBUG_APK);
  sh(`am start -W -n ${MAIN} --ez wc_native_explorer false`);
  nodes = await until('ancien démarrage : la webview seule', (n) => webview(n) && !has(n, 'wc-explore') && !has(n, 'wc-native-bar'));
  await checkWeb('ancien démarrage', '/fr/');
  await sleep(2500);
  shot('13-ancien-demarrage');
  // Le même build debug, sans l'extra : natif.
  sh(`am force-stop ${APP}`);
  launch();
  await until('build debug, mode par défaut', (n) => has(n, 'wc-explore') && rows(n).length >= 3);
  shot('14-debug-natif');
  // Toucher → fiche, sur ce build debug (le seul qui écrit des repères) : trois fois.
  adb('logcat', '-c');
  for (let i = 0; i < 3; i++) {
    nodes = await ui();
    tap(rows(nodes)[i] ?? rows(nodes)[0]);
    await until('fiche (mesure)', (n) => has(n, 'wc-fiche') && n.some((x) => x.text === 'Tamponner'));
    await backTo('retour (mesure)', (n) => !has(n, 'wc-fiche') && rows(n).length >= 3);
  }
  log(`toucher → fiche (logcat WCPerf, build debug), en ms : ${perf().join(', ') || 'aucune mesure'}`);

  // Hors ligne : la dernière liste connue, et le bandeau qui le dit.
  sh(`am force-stop ${APP}`);
  sh('svc wifi disable; svc data disable');
  await sleep(4000);
  launch();
  await until('liste gardée, hors ligne', (n) => rows(n).length >= 3, 40);
  // La liste a moins de 5 minutes : rien n'est relu, donc rien n'est signalé. Tirer pour rafraîchir échoue et le dit.
  sh('input swipe 540 700 540 1700 500');
  nodes = await until('bandeau hors ligne après avoir tiré', (n) => n.some((x) => x.text.startsWith('Hors ligne')), 40);
  log(nodes.find((n) => n.text.startsWith('Hors ligne')).text);
  await sleep(800);
  shot('15-hors-ligne');
  // Onglet Carte sans réseau : la page hors ligne embarquée n'a ni barre ni grain ; l'app offre le retour.
  tap(nodes.find((n) => n.text === 'Carte'));
  nodes = await until('page hors ligne avec le retour natif', (n) => has(n, 'wc-web-lost'), 40);
  await sleep(1000);
  shot('15b-hors-ligne-carte');
  tap(nodes.find((n) => n.id === 'wc-web-lost'));
  await until('retour à Explorer depuis la page hors ligne', (n) => has(n, 'wc-explore') && has(n, 'wc-native-bar'), 20);
  sh('svc wifi enable; svc data enable');
  await sleep(8000);

  // Texte à 200 % : l'activité est recréée, les écrans restent lisibles.
  sh('settings put system font_scale 2.0');
  await until('Explorer à 200 %', (n) => rows(n).length >= 2, 40);
  await sleep(2500);
  shot('16-explorer-police-200');
  open(link);
  await until('fiche à 200 %', (n) => has(n, 'wc-fiche') && n.some((x) => x.text === 'Tamponner'), 40);
  await sleep(3000);
  shot('17-fiche-police-200');
  sh('input swipe 500 1700 500 600 400');
  await sleep(1500);
  shot('18-fiche-police-200-suite');
  sh('settings put system font_scale 1.0');
}
console.log('fumée Android : OK');
