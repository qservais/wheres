#!/usr/bin/env node
// Test de fumée Android (CI, émulateur) : l'APK debug est lancé, on interroge sa webview par le protocole DevTools
// (ouvert dans les builds debug) pour prouver ce qu'aucun test web ne voit : le site est chargé, le mode app est posé
// et le pont Capacitor est bien injecté sur une page distante (server.url).
// Prérequis : `adb forward tcp:9222 localabstract:webview_devtools_remote_<pid>` (fait par le workflow).
import assert from 'node:assert/strict';

const CHECK = `JSON.stringify({
  url: location.href,
  app: document.documentElement.dataset.app ?? null,
  natif: !!window.Capacitor?.isNativePlatform?.(),
  plugins: ['App', 'Haptics', 'Share', 'SplashScreen', 'StatusBar', 'LocalNotifications'].filter((p) => !window.Capacitor?.Plugins?.[p]),
  piedVisible: !!document.querySelector('.app-footer:not(.compact)')?.checkVisibility?.(),
  barre: !!document.querySelector('[data-tabbar]')?.checkVisibility?.(),
})`;

let horsLigne = 0; // nombre de fois où l'app a montré sa page hors ligne (réseau de l'émulateur pas encore prêt au lancement)
async function evaluate() {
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
    const { result: r } = await call('Runtime.evaluate', { expression: CHECK, returnByValue: true });
    return JSON.parse(r.result.value);
  } finally { ws.close(); }
}

// La page distante peut mettre quelques secondes à arriver sur un émulateur sans accélération graphique.
let state, error;
for (let i = 0; i < 20; i++) {
  try { state = await evaluate(); if (state.app && state.barre) break; } catch (e) { error = e; }
  await new Promise((r) => setTimeout(r, 3000));
}
console.log(state ?? String(error));
console.log(`page hors ligne vue ${horsLigne} fois avant le chargement`);
assert.ok(state, `webview injoignable : ${error}`);
assert.equal(new URL(state.url).hostname, 'wheres.coffee');
assert.equal(state.app, 'android', 'mode app non posé (User-Agent ?)');
assert.equal(state.natif, true, 'pont Capacitor absent sur la page distante');
assert.deepEqual(state.plugins, [], 'plugins natifs manquants');
assert.equal(state.piedVisible, false, 'le pied de page web est visible dans l’app');
assert.equal(state.barre, true, 'barre de navigation invisible');
console.log('fumée Android : OK');
