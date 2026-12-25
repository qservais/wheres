// Enrichissement natif dans la coque Capacitor (mobile/) : n'appelle que window.Capacitor.Plugins.*, ne fait rien hors de l'app.
// Règle de parité : docs/superpowers/specs/2026-12-22-app-mobile-design.md. Aucune dépendance npm Capacitor dans le build web.

import { COFFEE_LINES } from '../lib/coffee-lines';
import { GUIDE } from '../lib/features';
import { locationAllowed } from '../lib/locate';
import { brusselsMidnight, lastDay, offerCafe, offerText } from '../lib/offers';
import { track } from './analytics';
import { bindTour } from './coffee-tour';
import type { Phone } from './guide';
import { go, mount } from './screen';

export type Plugin = Record<string, (...args: any[]) => any>;
const plugin = (name: string): Plugin | undefined => (globalThis as any).Capacitor?.Plugins?.[name];
/** Un plugin absent ou qui échoue ne casse jamais la page. */
const call = async (name: string, method: string, arg?: unknown) => { try { return await plugin(name)?.[method]?.(arg); } catch { /* enrichissement seulement */ } };

export type HapticKind = 'checkin' | 'sticker' | 'secret' | 'like' | 'tab';
/** Un moment gagné : notification « succès ». Un sticker qui se plaque : impact franc. Un simple toucher : impact léger. */
export const hapticFor = (kind: HapticKind): ['notification' | 'impact', { type: 'SUCCESS' } | { style: 'HEAVY' | 'LIGHT' }] =>
  kind === 'checkin' || kind === 'secret' ? ['notification', { type: 'SUCCESS' }]
  : kind === 'sticker' ? ['impact', { style: 'HEAVY' }]
  : ['impact', { style: 'LIGHT' }];
export const haptic = (kind: HapticKind) => call('Haptics', ...hapticFor(kind));

/** Lien universel ouvert par le système : chemin à charger dans la webview, null si l'URL n'est pas du site. */
export function deepLinkPath(url: string): string | null {
  let u: URL;
  try { u = new URL(url); } catch { return null; }
  // Un chemin en « //hôte » serait relu par location.href comme une autre origine.
  return u.origin === 'https://wheres.coffee' && !u.pathname.startsWith('//') ? u.pathname + u.search + u.hash : null;
}

const REMINDER_KEY = 'wc:app:weekend-reminder';
/** Samedi 10:00, chaque semaine. L'échéance est calculée par le système (heure locale, changements d'heure compris) : weekday Capacitor 1 = dimanche … 7 = samedi. */
export const WEEKEND_REMINDER = {
  id: 1001,
  title: 'Le week-end commence bien',
  body: 'Le prochain café est peut-être tout près. Ouvre la carte et ajoute un tampon à ton passeport.',
  schedule: { on: { weekday: 7, hour: 10, minute: 0 }, allowWhileIdle: true },
};
export const weekendReminderOn = () => localStorage.getItem(REMINDER_KEY) === '1';
/** Active le rappel (après accord du système, demandé à ce moment-là) ou le coupe ; renvoie l'état réel. */
export async function setWeekendReminder(on: boolean): Promise<boolean> {
  const ln = plugin('LocalNotifications');
  try {
    if (!ln) return false;
    if (on) {
      if ((await ln.requestPermissions()).display !== 'granted') return false;
      await ln.schedule({ notifications: [WEEKEND_REMINDER] });
      localStorage.setItem(REMINDER_KEY, '1');
    } else {
      await ln.cancel({ notifications: [{ id: WEEKEND_REMINDER.id }] });
      localStorage.removeItem(REMINDER_KEY);
    }
    return on;
  } catch {
    return weekendReminderOn();
  }
}

/** Le rappel du samedi, et la pause café du jour qui le lui laisse ou le reprend. */
async function switchWeekend(on: boolean) {
  const now = await setWeekendReminder(on);
  if (dailyOn()) await armDaily().catch(() => {});
  return now;
}

const DAILY_KEY = 'wc:app:daily'; // absent = coupé ; sinon, jour de la dernière programmation
const DAILY_DAYS = 14;
export const dailyOn = () => localStorage.getItem(DAILY_KEY) !== null;
/**
 * « La pause café du jour » : les 14 prochaines, à 10:00 heure locale, une phrase différente chaque jour. Programmées à l'avance : aucun code à nous ne tourne à 10:00.
 * Reprogrammées à l'ouverture de l'app ; sans ouverture pendant 14 jours, elles s'arrêtent. Samedi laissé au rappel du week-end s'il est actif : une seule notification à 10:00.
 */
export function dailyNotifications(now: Date, skipSaturday: boolean) {
  const list = [];
  for (let d = 0; list.length < DAILY_DAYS; d++) {
    const at = new Date(now.getFullYear(), now.getMonth(), now.getDate() + d, 10);
    if (at <= now || (skipSaturday && at.getDay() === 6)) continue;
    const day = Math.floor(Date.UTC(at.getFullYear(), at.getMonth(), at.getDate()) / 864e5);
    list.push({ id: 1100 + list.length, title: 'La pause café du jour', body: COFFEE_LINES[day % COFFEE_LINES.length], schedule: { at, allowWhileIdle: true }, extra: { url: 'https://wheres.coffee/fr/explore/' } });
  }
  return list;
}
/** Mêmes identifiants à chaque fois : la nouvelle série remplace l'ancienne. */
async function armDaily() {
  await plugin('LocalNotifications')!.schedule({ notifications: dailyNotifications(new Date(), weekendReminderOn()) });
  localStorage.setItem(DAILY_KEY, new Date().toDateString());
}
export async function setDaily(on: boolean): Promise<boolean> {
  const ln = plugin('LocalNotifications');
  try {
    if (!ln) return false;
    if (on) {
      if ((await ln.requestPermissions()).display !== 'granted') return false;
      await armDaily();
    } else {
      await ln.cancel({ notifications: Array.from({ length: DAILY_DAYS }, (_, i) => ({ id: 1100 + i })) });
      localStorage.removeItem(DAILY_KEY);
    }
    return on;
  } catch {
    return dailyOn();
  }
}
/** Une fois par jour au plus : les 14 jours repartent d'aujourd'hui. */
function keepDaily() {
  const refresh = () => { if (dailyOn() && localStorage.getItem(DAILY_KEY) !== new Date().toDateString()) armDaily().catch(() => { /* réessayé à la prochaine ouverture */ }); };
  mount('main', refresh);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState !== 'hidden') refresh(); });
}

const BONS_KEY = 'wc:app:bons'; // absent = coupé ; sinon « date (ms) de la dernière mise à jour, espace, compte »
const BONS_IDS = Array.from({ length: 10 }, (_, i) => ({ id: 1200 + i }));
export const bonsOn = () => localStorage.getItem(BONS_KEY) !== null;
export interface BonToRemind { title: string; cafeName: string; endsAt: string | null; usedAt: string | null }
/**
 * Trois jours avant le dernier jour d'un bon encore à utiliser, à 11:00 : une seule fois par bon, et une seule notification si plusieurs finissent le même jour.
 * Une heure déjà passée n'est jamais reprogrammée. L'usage peut avoir eu lieu depuis la dernière ouverture (ou à la caisse du café) : le texte le demande.
 */
export function bonNotifications(bons: BonToRemind[], now = new Date()) {
  const days = new Map<number, BonToRemind[]>();
  for (const b of bons) {
    if (b.usedAt || !b.endsAt) continue;
    const last = new Date(+new Date(b.endsAt) - 1).toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' });
    const at = brusselsMidnight(last, -3) + 11 * 36e5;
    if (at > +now) days.set(at, [...(days.get(at) ?? []), b]);
  }
  return [...days].sort(([a], [b]) => a - b).slice(0, BONS_IDS.length).map(([at, [b, ...more]], i) => {
    const until = lastDay(new Date(b.endsAt!), 'fr');
    return {
      ...BONS_IDS[i], title: more.length ? 'Tes bons se terminent bientôt' : 'Ton bon se termine bientôt',
      body: more.length ? `Pas encore utilisés ? ${more.length + 1} bons sont valables jusqu’au ${until}.` : `Pas encore utilisé ? « ${offerText(b.title)} » chez ${offerCafe(b.cafeName)}, valable jusqu’au ${until}.`,
      schedule: { at: new Date(at), allowWhileIdle: true }, extra: { url: 'https://wheres.coffee/fr/passport/portefeuille/#bons' },
    };
  });
}
/** Relit mes bons et remplace la série : un bon utilisé, ou un autre compte, n'y est plus. */
async function armBons() {
  const ln = plugin('LocalNotifications')!, who = whoami();
  const res = await fetch('/api/shop/');
  if (!res.ok) throw new Error(`bons ${res.status}`);
  const list = bonNotifications(((await res.json()) as { redemptions: BonToRemind[] | null }).redemptions ?? []);
  await ln.cancel({ notifications: BONS_IDS });
  if (list.length) await ln.schedule({ notifications: list });
  localStorage.setItem(BONS_KEY, `${Date.now()} ${who}`);
}
/** Un changement à la fois : couper pendant une actualisation attend qu'elle finisse, puis annule tout. */
let bonsTurn: Promise<unknown> = Promise.resolve();
const inTurn = <T>(fn: () => Promise<T>): Promise<T> => { const next = bonsTurn.then(fn); bonsTurn = next.catch(() => {}); return next; };
export const setBons = (on: boolean): Promise<boolean> => inTurn(async () => {
  const ln = plugin('LocalNotifications');
  try {
    if (!ln) return false;
    if (on) {
      if ((await ln.requestPermissions()).display !== 'granted') return false;
      await armBons();
    } else {
      await ln.cancel({ notifications: BONS_IDS });
      localStorage.removeItem(BONS_KEY);
    }
    return on;
  } catch {
    return bonsOn();
  }
});
/** À l'ouverture et au retour dans l'app (une fois par heure au plus), au portefeuille, après un échange, au changement de compte. */
function keepBons() {
  const refresh = () => inTurn(async () => {
    if (!bonsOn() || document.visibilityState === 'hidden') return;
    const [at, who = ''] = localStorage.getItem(BONS_KEY)!.split(' '), moved = who !== whoami();
    if (!moved && Date.now() - Number(at) < 36e5 && !/portefeuille|[?&]echange=/.test(location.href)) return;
    if (moved) await call('LocalNotifications', 'cancel', { notifications: BONS_IDS }); // les bons du compte précédent
    await armBons();
  }).catch(() => { /* hors ligne : réessayé à la prochaine ouverture */ });
  mount('main', () => { refresh(); });
  document.addEventListener('visibilitychange', () => { refresh(); });
}

/** « Tester mes notifications » : une vraie notification locale dans 10 secondes, le temps de verrouiller. Prouve l'accord, l'affichage et le lien ; pas le passage près d'un café. */
export async function testNotification(url = 'https://wheres.coffee/fr/explore/'): Promise<boolean> {
  const ln = plugin('LocalNotifications');
  try {
    if (!ln || (await ln.requestPermissions()).display !== 'granted') return false;
    await ln.schedule({ notifications: [{
      id: 1002, title: 'Ça marche', body: 'Tes notifications arrivent bien. Touche celle-ci : elle doit ouvrir une page de Where’s Coffee?.',
      schedule: { at: new Date(Date.now() + 1e4), allowWhileIdle: true }, extra: { url },
    }] });
    return true;
  } catch { return false; }
}

const NEARBY_KEY = 'wc:app:nearby'; // absent = coupé ; sinon, date (ms) du dernier armement
const NEARBY_REFUSED = 'Impossible de l’activer. Dans Réglages, autorise les notifications et la position exacte de Where’s Coffee?, puis réessaie.';
const NEARBY_ME = 'wc:app:nearby-me'; // compte pour lequel les messages ont été écrits
const NEARBY_FRESH = 36e5;
const whoami = () => document.querySelector<HTMLMetaElement>('meta[name="wc-me"]')?.content ?? '';
export interface NearbyStatus { notifications: boolean; lockScreen: boolean; location: boolean; precise: boolean; armedAt: number; failed: number; quiet: number; cafes: { name: string; url: string }[] }
/** Ce qui empêche la surveillance, dit au membre avec le geste à faire ; vide si tout va bien. */
export const nearbyProblem = (s: NearbyStatus) =>
  !s.notifications ? 'Les notifications sont coupées : autorise-les dans Réglages, Where’s Coffee?.'
  : !s.location ? 'La position est coupée : autorise-la « Lorsque l’app est active » dans Réglages, Where’s Coffee?.'
  : !s.precise ? 'La position est approximative : active « Position exacte » dans Réglages, Where’s Coffee?.'
  : !s.lockScreen ? 'Les notifications n’apparaissent pas sur l’écran verrouillé : change-le dans Réglages, Where’s Coffee?.'
  : s.failed ? `Ton iPhone a refusé ${s.failed} café${s.failed > 1 ? 's' : ''} sur ${s.failed + s.cafes.length}. Touche Actualiser.`
  : !s.cafes.length ? 'Aucun café à surveiller autour de toi pour l’instant.' : '';
export const nearbyOn = () => localStorage.getItem(NEARBY_KEY) !== null;
/** « Arrête-toi pour un café » (iPhone, NearbyPlugin.swift) : arme les abords des cafés proches ou les oublie ; renvoie l'état réel. */
export async function setNearby(on: boolean, ask = true): Promise<boolean> {
  const nearby = plugin('Nearby');
  try {
    if (!nearby) return false;
    if (on) {
      const who = whoami();
      const me = await fetch('/api/proximite.json').then((r) => (r.ok ? r.text() : undefined)).catch(() => undefined); // sans réponse : messages neutres
      const armed = (await nearby.arm({ ask, me })).on; // faux = autorisation refusée ou retirée depuis ; une panne passe par le catch
      if (armed && ask) track('alerts_on');
      if (armed) { localStorage.setItem(NEARBY_KEY, String(Date.now())); localStorage.setItem(NEARBY_ME, who); }
      // En silence, le choix du membre reste : la surveillance reprend seule quand l'autorisation revient, et Paramètres dit ce qui bloque.
      else if (ask) localStorage.removeItem(NEARBY_KEY);
      return armed || nearbyOn();
    }
    await nearby.disarm();
    localStorage.removeItem(NEARBY_KEY);
    return false;
  } catch {
    return nearbyOn();
  }
}

/** Ce que le guide de première ouverture peut demander à ce téléphone (guide.ts). */
function phoneForGuide(): Phone {
  const near = plugin('Nearby'), ln = plugin('LocalNotifications');
  const status = async (): Promise<NearbyStatus | undefined> => call('Nearby', 'status');
  return {
    located: async () => (near ? Boolean((await status())?.location) : locationAllowed()),
    askLocation: near?.askLocation && (async () => Boolean((await call('Nearby', 'askLocation'))?.on)),
    notified: async () => Boolean((await status())?.notifications),
    alertsOn: async () => { const s = nearbyOn() ? await status() : undefined; return Boolean(s && !nearbyProblem(s)); },
    // La réponse vient de ce que le téléphone a vraiment programmé, pas de notre préférence.
    enableAlerts: near?.arm && near.status && (async () => {
      const before = Date.now();
      await setNearby(true);
      const s = await status();
      if (!s?.notifications || !s.location) return 'refused';
      if (!s.precise) return 'precise';
      if (s.armedAt < before - 1000 || (s.failed && !s.cafes.length)) return 'offline';
      return s.cafes.length ? 'on' : 'none';
    }),
    reminderOn: weekendReminderOn,
    enableReminder: ln && (async () => {
      if (!await switchWeekend(true)) return false;
      const pending: { notifications?: { id: number }[] } | undefined = await call('LocalNotifications', 'getPending');
      return !pending?.notifications || pending.notifications.some((n) => n.id === WEEKEND_REMINDER.id);
    }),
    tap: () => { haptic('tab'); },
  };
}
let guide: typeof import('./guide') | undefined;
/** Chargé seulement dans l'app : le site ne porte pas ce poids. */
function loadGuide() {
  if (!GUIDE || !document.querySelector('dialog[data-guide]')) return;
  document.documentElement.dataset.guide = '';
  let keys: string[] = [];
  try { keys = Object.keys(localStorage); } catch { /* stockage refusé */ }
  // Adresse qui a ouvert l'app, si elle mène ailleurs qu'à l'accueil.
  const launch = async () => { const url: string | undefined = (await call('App', 'getLaunchUrl'))?.url; return url && !/^\/([a-z]{2}\/)?$/.test(deepLinkPath(url) ?? '/') ? url : null; };
  import('./guide').then((g) => { guide = g; g.initGuide(phoneForGuide(), launch, keys); })
    .catch(() => { delete document.documentElement.dataset.guide; document.dispatchEvent(new Event('wc:guide-end')); });
}

/** Les cafés surveillés suivent le membre : à l'ouverture et au retour dans l'app (une fois par heure au plus), après un passage, au changement de compte. */
function keepNearby() {
  let busy = false;
  const refresh = async (force = false) => {
    if (busy || !nearbyOn() || document.visibilityState === 'hidden') return;
    const moved = whoami() !== (localStorage.getItem(NEARBY_ME) ?? '');
    if (!force && !moved && Date.now() - Number(localStorage.getItem(NEARBY_KEY)) < NEARBY_FRESH) return;
    busy = true;
    if (moved) await call('Nearby', 'disarm'); // les messages citent les stickers du compte précédent
    await setNearby(true, false);
    busy = false;
  };
  mount('main', () => { refresh(); });
  document.addEventListener('visibilitychange', () => { refresh(); });
  document.addEventListener('wc:haptic', (e) => { if ((e as CustomEvent<HapticKind>).detail === 'checkin') refresh(true); });
}

/** Paramètres : l'essai, et ce que l'iPhone surveille vraiment. */
function bindNotificationTools() {
  mount<HTMLButtonElement>('[data-notif-test]', (btn) => btn.addEventListener('click', async () => {
    const msg = document.querySelector('[data-notif-test-msg]')!;
    btn.disabled = true;
    const s: NearbyStatus | undefined = await call('Nearby', 'status');
    msg.textContent = (await testNotification(s?.cafes[0]?.url))
      ? 'Elle arrive dans 10 secondes : verrouille ton téléphone, puis touche-la.'
      : 'Impossible : autorise les notifications de Where’s Coffee? dans les réglages de ton téléphone, puis réessaie.';
    btn.disabled = false;
  }));
  mount('[data-nearby-diag]', (box) => {
    const part = <T extends HTMLElement>(s: string) => box.querySelector<T>(s)!;
    const show = async () => {
      const s: NearbyStatus | undefined = await call('Nearby', 'status'); // coque d'avant : pas de diagnostic
      box.hidden = !s || !nearbyOn();
      if (!s) return;
      part('[data-diag-state]').textContent = nearbyProblem(s) || `${s.cafes.length} café${s.cafes.length > 1 ? 's' : ''} sous surveillance.`;
      part('[data-diag-when]').textContent = s.armedAt ? `Dernière actualisation : ${new Date(s.armedAt).toLocaleString('fr-BE', { dateStyle: 'long', timeStyle: 'short' })}.` : 'Pas encore actualisé.';
      part('[data-diag-quiet]').textContent = s.quiet ? `${s.quiet} café${s.quiet > 1 ? 's' : ''} déjà signalé${s.quiet > 1 ? 's' : ''} cette semaine : silence autour.` : '';
      part('details').hidden = !s.cafes.length;
      part('ul').replaceChildren(...s.cafes.flatMap((c) => {
        const path = deepLinkPath(c.url);
        if (!path) return [];
        const li = document.createElement('li'), a = document.createElement('a');
        a.href = path; a.textContent = c.name; li.appendChild(a);
        return [li];
      }));
    };
    show();
    part<HTMLButtonElement>('[data-diag-refresh]').addEventListener('click', async (e) => {
      const btn = e.currentTarget as HTMLButtonElement;
      btn.disabled = true;
      await setNearby(true, false);
      await show();
      btn.disabled = false;
    });
    document.querySelector('[data-nearby]')?.addEventListener('wc:set', show);
  });
}

/**
 * La webview redemande la position à chaque ouverture, en plus de l'accord donné à l'app : la coque répond à sa place (NearbyPlugin.swift),
 * et l'app comme le widget vivent sur une seule autorisation.
 */
function useNativeLocation() {
  const nearby = plugin('Nearby');
  if (!nearby?.position) return; // Android, ou coque d'avant
  const getCurrentPosition: Geolocation['getCurrentPosition'] = (ok, ko, options) => {
    nearby.position({ precise: options?.enableHighAccuracy === true }).then(
      ({ lat, lon, accuracy }: { lat: number; lon: number; accuracy: number }) => ok({ coords: { latitude: lat, longitude: lon, accuracy }, timestamp: Date.now() } as GeolocationPosition),
      (e: { code?: string; message?: string }) => ko?.({ code: Number(e?.code) || 2, message: e?.message ?? '' } as GeolocationPositionError),
    );
  };
  Object.defineProperty(navigator, 'geolocation', { value: { getCurrentPosition }, configurable: true });
}

/** Connexion Apple et Google (SignInPlugin.swift) : la fenêtre du système rend un jeton, le formulaire le porte au serveur, qui le vérifie. */
function bindSignIn() {
  const signIn = plugin('SignIn');
  if (signIn) mount('[data-native-signins]', (box) => {
  box.hidden = false;
  const error = box.querySelector<HTMLElement>('[data-native-error]')!;
  box.querySelectorAll<HTMLFormElement>('[data-native-signin]').forEach((form) => form.addEventListener('submit', async (e) => {
    e.preventDefault();
    error.hidden = true;
    try {
      const got = await signIn[form.dataset.nativeSignin!]({ clientId: form.dataset.client });
      for (const name of ['token', 'nonce', 'firstName', 'lastName']) form.querySelector<HTMLInputElement>(`[name="${name}"]`)!.value = got[name] ?? '';
      form.submit();
    } catch (err) {
      error.hidden = (err as { code?: string })?.code === 'CANCELED'; // fenêtre refermée : rien à signaler
    }
  }));
  });
}

const SYNCED = 'wc:stickers-synced';
/** Donne ma collection au téléphone (StickersPlugin.swift) : les widgets et iMessage la lisent sans ouvrir l'app. */
function bindStickers() {
  const st = plugin('Stickers');
  if (!st) return;
  const sync = async () => {
    try {
      const res = await fetch('/api/stickers.json');
      if (!res.ok) return;
      await st.save({ json: await res.text() });
      sessionStorage.setItem(SYNCED, '1');
    } catch { /* hors ligne : la dernière collection reste */ }
  };
  // À l'ouverture de l'app, sur le passeport, après une visite confirmée ou un sticker gagné. On se connecte et se déconnecte sur ces deux pages : la suivante resynchronise.
  mount('main', () => {
    if (/\/(connexion|profil\/parametres)\//.test(location.pathname)) sessionStorage.removeItem(SYNCED);
    else if (location.pathname.includes('/passport/') || !sessionStorage.getItem(SYNCED)) sync();
  });
  document.addEventListener('wc:haptic', (e) => { if ((e as CustomEvent<HapticKind>).detail !== 'like' && (e as CustomEvent<HapticKind>).detail !== 'tab') sync(); });
}

/** Interrupteur de Paramètres réglé sur l'appareil : reflète l'état réel, et explique si le système refuse. */
function bindSwitch(name: string, isOn: () => boolean, set: (on: boolean) => Promise<boolean>, refused: string) {
  mount<HTMLInputElement>(`[data-${name}]`, (sw) => {
    sw.checked = isOn();
    sw.addEventListener('change', async () => {
      const want = sw.checked;
      sw.checked = await set(want);
      sw.dispatchEvent(new Event('wc:set'));
      const msg = document.querySelector(`[data-${name}-msg]`);
      if (msg) msg.textContent = want && !sw.checked ? refused : '';
    });
  });
}

export function initNative() {
  if (!document.documentElement.dataset.app) return;

  // Barre d'état accordée au papier Crema : « LIGHT » = contenu sombre sur fond clair. Le fond est sans effet sur Android 15+ (bord à bord imposé).
  call('StatusBar', 'setStyle', { style: 'LIGHT' });
  call('StatusBar', 'setBackgroundColor', { color: '#F5EDDA' });
  call('SplashScreen', 'hide'); // ce module s'exécute une fois la page analysée et stylée
  call('Intro', 'ready'); // iPhone : l'intro du téléphone peut se lever

  const app = plugin('App');
  // Écouter « backButton » coupe le comportement par défaut d'Android : on le refait, puis on quitte en bout d'historique.
  app?.addListener?.('backButton', ({ canGoBack }: { canGoBack: boolean }) => (guide?.guideBack() ? undefined : canGoBack ? history.back() : app.exitApp()));
  app?.addListener?.('appUrlOpen', ({ url }: { url: string }) => { const path = deepLinkPath(url); if (path) go(path); });
  // Notification touchée : celle d'un café ouvre sa fiche.
  plugin('LocalNotifications')?.addListener?.('localNotificationActionPerformed', ({ notification }: any) => {
    const path = deepLinkPath(notification?.extra?.url);
    if (path) go(path);
  });

  // WebView Android : pas de Web Share. Posé depuis le <head>, donc avant les composants qui testent « 'share' in navigator ».
  const share = plugin('Share');
  if (share && !('share' in navigator)) Object.defineProperty(navigator, 'share', { value: (data: ShareData) => share.share(data), configurable: true });

  useNativeLocation(); // comme le partage : avant les composants qui lisent navigator.geolocation
  bindSignIn();

  // Retour sur une page gardée en mémoire : le lien qui y était resté « appuyé » se relâche.
  addEventListener('pageshow', () => document.querySelectorAll<HTMLElement>('[data-going]').forEach((el) => delete el.dataset.going));
  // WebKit sur iOS peut ignorer :active au toucher tant que la page n'écoute pas touchstart : sans cet écouteur vide, pas d'état pressé garanti.
  document.addEventListener('touchstart', () => {}, { passive: true });

  // Les composants annoncent leurs moments (« wc:haptic ») ; preventDefault leur dit que l'app a répondu (pas de vibration web en double).
  document.addEventListener('wc:haptic', (e) => { e.preventDefault(); haptic((e as CustomEvent<HapticKind>).detail); });
  // En capture : avant le routeur, qui rouvrirait l'onglet.
  document.addEventListener('click', (e) => {
    const t = e.target as Element;
    const tab = t.closest<HTMLAnchorElement>('[data-tabbar] .tab');
    if (t.closest('.like-btn')) haptic('like');
    else if (tab) {
      haptic('tab');
      // Onglet déjà affiché : on remonte en haut de page, comme une barre d'onglets native, au lieu de recharger.
      if (tab.href === location.href) {
        e.preventDefault();
        scrollTo({ top: 0, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' });
      }
    }
  }, true);
  // Le lien touché reste « appuyé » (app.css) jusqu'à l'écran suivant : celui que le routeur ouvre, et celui qu'il laisse au navigateur.
  document.addEventListener('astro:before-preparation', ({ sourceElement: a }) => { if (a instanceof HTMLAnchorElement && a.pathname !== location.pathname) a.dataset.going = ''; });
  document.addEventListener('click', (e) => {
    const a = (e.target as Element).closest<HTMLAnchorElement>('a[href]');
    if (a && !e.defaultPrevented && !a.target && a.origin === location.origin && a.pathname !== location.pathname) a.dataset.going = '';
  });
  // Check-in confirmé arrivé avec la page (formulaire sans fetch) : le sticker « Tamponné ! » y est déjà.
  mount('[data-moment]', () => { haptic('checkin'); });

  bindStickers();
  const tour = plugin('Tour'); // iPhone, iOS 16.2 et plus
  if (tour) bindTour(tour, whoami);

  // Moi → Paramètres : états locaux à l'appareil, coupés par défaut.
  const refused = 'Impossible d’activer le rappel. Autorise les notifications de Where’s Coffee? dans les réglages de ton téléphone, puis réessaie.';
  bindSwitch('weekend-reminder', weekendReminderOn, switchWeekend, refused);
  bindSwitch('daily', dailyOn, setDaily, refused);
  keepDaily();
  bindSwitch('bons', bonsOn, setBons, 'Impossible d’activer le rappel. Vérifie ta connexion, et que les notifications de Where’s Coffee? sont autorisées dans les réglages de ton téléphone.');
  keepBons();
  bindNotificationTools();
  loadGuide();
  if (plugin('Nearby')) {
    mount('[data-nearby-row]', (row) => { row.hidden = false; });
    bindSwitch('nearby', nearbyOn, setNearby, NEARBY_REFUSED);
    keepNearby();
  }
}
