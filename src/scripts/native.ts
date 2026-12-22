// Enrichissement natif dans la coque Capacitor (mobile/) : n'appelle que window.Capacitor.Plugins.*, ne fait rien hors de l'app.
// Règle de parité : docs/superpowers/specs/2026-12-22-app-mobile-design.md. Aucune dépendance npm Capacitor dans le build web.

type Plugin = Record<string, (...args: any[]) => any>;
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

export function initNative() {
  if (!document.documentElement.dataset.app) return;

  // Barre d'état accordée au papier Crema : « LIGHT » = contenu sombre sur fond clair. Le fond est sans effet sur Android 15+ (bord à bord imposé).
  call('StatusBar', 'setStyle', { style: 'LIGHT' });
  call('StatusBar', 'setBackgroundColor', { color: '#F5EDDA' });
  call('SplashScreen', 'hide'); // ce module s'exécute une fois la page analysée et stylée

  const app = plugin('App');
  // Écouter « backButton » coupe le comportement par défaut d'Android : on le refait, puis on quitte en bout d'historique.
  app?.addListener?.('backButton', ({ canGoBack }: { canGoBack: boolean }) => (canGoBack ? history.back() : app.exitApp()));
  app?.addListener?.('appUrlOpen', ({ url }: { url: string }) => { const path = deepLinkPath(url); if (path) location.href = path; });

  // WebView Android : pas de Web Share. Posé depuis le <head>, donc avant les composants qui testent « 'share' in navigator ».
  const share = plugin('Share');
  if (share && !('share' in navigator)) Object.defineProperty(navigator, 'share', { value: (data: ShareData) => share.share(data), configurable: true });

  // Les composants annoncent leurs moments (« wc:haptic ») ; preventDefault leur dit que l'app a répondu (pas de vibration web en double).
  document.addEventListener('wc:haptic', (e) => { e.preventDefault(); haptic((e as CustomEvent<HapticKind>).detail); });
  document.addEventListener('click', (e) => {
    const t = e.target as Element;
    if (t.closest('.like-btn')) haptic('like');
    else if (t.closest('[data-tabbar] .tab')) haptic('tab');
  });
  // Check-in confirmé arrivé par rechargement (formulaire sans fetch) : le sticker « Tamponné ! » est déjà dans la page.
  if (document.querySelector('[data-moment]')) haptic('checkin');

  // Rappel du week-end (Moi → Paramètres) : état local à l'appareil, coupé par défaut.
  const sw = document.querySelector<HTMLInputElement>('[data-weekend-reminder]');
  if (sw) {
    sw.checked = weekendReminderOn();
    sw.addEventListener('change', async () => {
      const want = sw.checked;
      sw.checked = await setWeekendReminder(want);
      const msg = document.querySelector('[data-weekend-msg]');
      if (msg) msg.textContent = want && !sw.checked ? 'Impossible d’activer le rappel. Autorise les notifications de Where’s Coffee? dans les réglages de ton téléphone, puis réessaie.' : '';
    });
  }
}
