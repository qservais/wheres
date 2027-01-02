import { afterEach, describe, expect, it, vi } from 'vitest';
import { COFFEE_LINES } from '../../src/lib/coffee-lines';
import rappels from '../../mobile/ios/App/Shared/Rappels.swift?raw';
import routeur from '../../mobile/ios/App/App/NativeRoot.swift?raw';
import { WEEKEND_REMINDER, bonNotifications, bonsOn, setBons, dailyNotifications, dailyOn, setDaily, deepLinkPath, haptic, hapticFor, initNative, nearbyOn, nearbyProblem, setNearby, testNotification, setWeekendReminder, weekendReminderOn } from '../../src/scripts/native';

// Faux Capacitor : chaque appel de plugin est noté « Plugin.méthode », avec son premier argument.
type Call = [string, unknown?];
function fakeCapacitor(overrides: Record<string, Record<string, (a?: any, b?: any) => unknown>> = {}) {
  const calls: Call[] = [];
  const rec = (name: string, methods: string[]) => Object.fromEntries(methods.map((m) => [m, (a?: unknown, b?: unknown) => {
    calls.push([`${name}.${m}`, a]);
    return overrides[name]?.[m]?.(a, b) ?? Promise.resolve();
  }]));
  vi.stubGlobal('Capacitor', { Plugins: {
    Haptics: rec('Haptics', ['impact', 'notification']),
    StatusBar: rec('StatusBar', ['setStyle', 'setBackgroundColor']),
    SplashScreen: rec('SplashScreen', ['hide']),
    App: rec('App', ['addListener', 'exitApp']),
    Share: rec('Share', ['share']),
    LocalNotifications: rec('LocalNotifications', ['requestPermissions', 'schedule', 'cancel', 'addListener']),
  } });
  return calls;
}
function fakeStorage() {
  const m = new Map<string, string>();
  vi.stubGlobal('localStorage', { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v), removeItem: (k: string) => void m.delete(k) });
}
/** Page minimale : écouteurs du document, bouton retour, adresse (go() touche un lien : ici, il écrit l'adresse). `sw` = l'interrupteur du rappel s'il est dans la page. */
function fakePage(app?: 'ios' | 'android', sw?: { checked: boolean; addEventListener: (t: string, f: () => void) => void }) {
  const on: Record<string, (e: any) => void> = {};
  const msg = { textContent: '' };
  const going: { dataset: Record<string, string> }[] = []; // éléments que la page retrouve par [data-going]
  const listen = (t: string, f: (e: any) => void) => { const had = on[t]; on[t] = had ? (e) => { had(e); f(e); } : f; };
  const screen = { main: { closest: () => screen.main } }; // remplacé par un neuf : un autre écran
  vi.stubGlobal('document', {
    documentElement: { dataset: app ? { app } : {} },
    body: { appendChild: () => {} },
    createElement: () => ({ href: '', click() { location.href = this.href; }, remove: () => {} }),
    addEventListener: listen,
    querySelector: (s: string) => (s === '[data-weekend-reminder-msg]' ? msg : null),
    querySelectorAll: (s: string) => (s === '[data-going]' ? going : s === 'main' ? [screen.main] : s === '[data-weekend-reminder]' && sw ? [Object.assign(sw, { closest: () => null, dispatchEvent: () => true })] : []),
  });
  vi.stubGlobal('addEventListener', listen); // écouteurs de fenêtre : pageshow
  vi.stubGlobal('history', { back: vi.fn() });
  vi.stubGlobal('location', { href: '' });
  vi.stubGlobal('navigator', {});
  return { on, msg, going, screen };
}
const names = (calls: Call[]) => calls.map(([n]) => n);
afterEach(() => vi.unstubAllGlobals());

describe('retour haptique', () => {
  it('un moment gagné = succès, un sticker = impact franc, un toucher = impact léger', () => {
    expect(hapticFor('checkin')).toEqual(['notification', { type: 'SUCCESS' }]);
    expect(hapticFor('secret')).toEqual(['notification', { type: 'SUCCESS' }]);
    expect(hapticFor('sticker')).toEqual(['impact', { style: 'HEAVY' }]);
    expect(hapticFor('like')).toEqual(['impact', { style: 'LIGHT' }]);
    expect(hapticFor('tab')).toEqual(['impact', { style: 'LIGHT' }]);
  });
  it('appelle le plugin Haptics', async () => {
    const calls = fakeCapacitor();
    await haptic('checkin');
    await haptic('like');
    expect(calls).toEqual([['Haptics.notification', { type: 'SUCCESS' }], ['Haptics.impact', { style: 'LIGHT' }]]);
  });
  it('sans Capacitor, ou si le plugin échoue : rien ne casse', async () => {
    await expect(haptic('tab')).resolves.toBeUndefined();
    fakeCapacitor({ Haptics: { impact: () => Promise.reject(new Error('non implémenté')) } });
    await expect(haptic('tab')).resolves.toBeUndefined();
  });
});

describe('lien profond', () => {
  it('garde chemin, requête et ancre d’une URL du site', () => {
    expect(deepLinkPath('https://wheres.coffee/fr/belgique/liege/cafe-1/?scan=1#avis')).toBe('/fr/belgique/liege/cafe-1/?scan=1#avis');
    expect(deepLinkPath('https://wheres.coffee')).toBe('/');
  });
  it.each([
    'https://evil.invalid/fr/',
    'https://wheres.coffee.evil.invalid/fr/',
    'https://www.wheres.coffee/fr/',
    'http://wheres.coffee/fr/',
    'https://wheres.coffee:8443/fr/',
    'https://wheres.coffee//evil.invalid/fr/',
    'https://wheres.coffee/\\evil.invalid/fr/',
    'coffee.wheres.app://fr/carte/',
    'javascript:alert(1)',
    'pas une url',
    '',
  ])('ignore %s', (url) => expect(deepLinkPath(url)).toBeNull());
});

describe('rappel du week-end', () => {
  it('samedi 10:00 chaque semaine, texte du site sans tiret cadratin', () => {
    expect(WEEKEND_REMINDER.schedule.on).toEqual({ weekday: 7, hour: 10, minute: 0 }); // Capacitor : 1 = dimanche, 7 = samedi
    expect(`${WEEKEND_REMINDER.title} ${WEEKEND_REMINDER.body}`).not.toMatch(/[—–]/);
    expect(Number.isInteger(WEEKEND_REMINDER.id)).toBe(true);
  });
  it('coupé par défaut ; activé : permission demandée à ce moment-là, puis programmé et retenu', async () => {
    fakeStorage();
    const calls = fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display: 'granted' }) } });
    expect(weekendReminderOn()).toBe(false);
    expect(await setWeekendReminder(true)).toBe(true);
    expect(calls).toEqual([['LocalNotifications.requestPermissions', undefined], ['LocalNotifications.schedule', { notifications: [WEEKEND_REMINDER] }]]);
    expect(weekendReminderOn()).toBe(true);
  });
  it('permission refusée : rien de programmé, reste coupé', async () => {
    fakeStorage();
    const calls = fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display: 'denied' }) } });
    expect(await setWeekendReminder(true)).toBe(false);
    expect(names(calls)).toEqual(['LocalNotifications.requestPermissions']);
    expect(weekendReminderOn()).toBe(false);
  });
  it('désactivé : notification annulée, état oublié', async () => {
    fakeStorage();
    localStorage.setItem('wc:app:weekend-reminder', '1');
    const calls = fakeCapacitor();
    expect(await setWeekendReminder(false)).toBe(false);
    expect(calls).toEqual([['LocalNotifications.cancel', { notifications: [{ id: WEEKEND_REMINDER.id }] }]]);
    expect(weekendReminderOn()).toBe(false);
  });
  it('plugin absent ou en erreur : l’état réel ne change pas', async () => {
    fakeStorage();
    expect(await setWeekendReminder(true)).toBe(false);
    fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display: 'granted' }), schedule: () => Promise.reject(new Error('x')) } });
    expect(await setWeekendReminder(true)).toBe(false);
    expect(weekendReminderOn()).toBe(false);
  });
});

describe('la pause café du jour', () => {
  const at = (l: ReturnType<typeof dailyNotifications>) => l.map((n) => n.schedule.at);
  it('14 jours à 10:00, à venir seulement, une phrase différente chaque jour', () => {
    const before = dailyNotifications(new Date(2026, 11, 24, 9, 59), false), after = dailyNotifications(new Date(2026, 11, 24, 10), false);
    expect(at(before)[0]).toEqual(new Date(2026, 11, 24, 10));
    expect(at(after)[0]).toEqual(new Date(2026, 11, 25, 10));
    expect(before).toHaveLength(14);
    expect(new Set(before.map((n) => n.body)).size).toBe(14);
    expect(new Set(before.map((n) => n.id)).size).toBe(14);
    expect(before[1].body).toBe(after[0].body); // reprogrammer ne change pas la phrase d'un jour
  });
  it('changement d’heure : toujours 10:00 ; samedi laissé au rappel du week-end', () => {
    const list = dailyNotifications(new Date(2027, 2, 20, 12), true); // passage à l'heure d'été le 28 mars 2027
    expect(list).toHaveLength(14);
    expect(at(list).every((d) => d.getHours() === 10 && d.getDay() !== 6)).toBe(true);
  });
  it('phrases uniques, courtes, sans tiret cadratin', () => {
    expect(new Set(COFFEE_LINES).size).toBe(COFFEE_LINES.length);
    expect([...rappels.split('static let lines = [')[1].matchAll(/^ +"(.*)",?$/gm)].map((m) => m[1])).toEqual([...COFFEE_LINES]); // l'app iPhone porte les mêmes
    for (const l of COFFEE_LINES) { expect(l).not.toMatch(/[—–]/); expect(l.length).toBeLessThanOrEqual(110); }
  });
  it('coupée par défaut ; refus : rien ; accord : programmée ; coupée : les 14 annulées', async () => {
    fakeStorage();
    let display = 'denied';
    const calls = fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display }) } });
    expect(dailyOn()).toBe(false);
    expect(await setDaily(true)).toBe(false);
    display = 'granted';
    expect(await setDaily(true)).toBe(true);
    expect(dailyOn()).toBe(true);
    expect(await setDaily(false)).toBe(false);
    expect(dailyOn()).toBe(false);
    expect(names(calls)).toEqual(['LocalNotifications.requestPermissions', 'LocalNotifications.requestPermissions', 'LocalNotifications.schedule', 'LocalNotifications.cancel']);
    expect((calls[3][1] as any).notifications).toHaveLength(14);
  });
});

describe('fin de mes bons', () => {
  const bon = (endsAt: string | null, extra = {}) => ({ title: '-5 % sur ta commande', cafeName: 'Grain', endsAt, usedAt: null, ...extra });
  const FIN = '2027-01-24T23:00:00.000Z'; // dernier jour : 24 janvier
  it('trois jours avant le dernier jour, à 11 h ; jamais reprogrammé une fois l’heure passée', () => {
    const [n] = bonNotifications([bon(FIN)], new Date('2027-01-21T09:59:59Z'));
    expect(n.schedule.at.toISOString()).toBe('2027-01-21T10:00:00.000Z');
    expect(n.body).toBe('Pas encore utilisé ? « −5% sur ta commande » chez Grain, valable jusqu’au 24 janvier 2027.');
    expect(deepLinkPath(n.extra.url)).toBe('/fr/passport/portefeuille/#bons');
    expect(bonNotifications([bon(FIN)], new Date('2027-01-21T10:00:00Z'))).toEqual([]);
  });
  it('utilisé, expiré ou sans échéance : rien ; même dernier jour : une seule notification', () => {
    const now = new Date('2027-01-01T00:00:00Z');
    expect(bonNotifications([bon(FIN, { usedAt: FIN }), bon(null), bon('2026-12-31T23:00:00Z')], now)).toEqual([]);
    const two = bonNotifications([bon(FIN), bon(FIN)], now);
    expect(two).toHaveLength(1);
    expect(two[0].body).toBe('Pas encore utilisés ? 2 bons sont valables jusqu’au 24 janvier 2027.');
  });
  it('coupé par défaut ; refus : rien ; accord : la série remplace l’ancienne ; serveur en panne : pas activé ; coupé : tout annulé', async () => {
    fakeStorage(); fakePage('ios');
    let display = 'denied', ok = true;
    const calls = fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display }) } });
    vi.stubGlobal('fetch', async () => ({ ok, status: 500, json: async () => ({ redemptions: [bon('2099-01-24T23:00:00.000Z')] }) }));
    expect(bonsOn()).toBe(false);
    expect(await setBons(true)).toBe(false);
    display = 'granted'; ok = false;
    expect(await setBons(true)).toBe(false);
    expect(names(calls)).not.toContain('LocalNotifications.schedule');
    ok = true;
    expect(await setBons(true)).toBe(true);
    expect(names(calls).slice(-2)).toEqual(['LocalNotifications.cancel', 'LocalNotifications.schedule']);
    expect(await setBons(false)).toBe(false);
    expect(bonsOn()).toBe(false);
    expect((calls.at(-1)![1] as any).notifications).toHaveLength(10);
  });
  it('coupé pendant une actualisation lente : reste coupé, tout est annulé en dernier', async () => {
    fakeStorage(); fakePage('ios');
    const calls = fakeCapacitor();
    localStorage.setItem('wc:app:bons', '0 ');
    let answer!: () => void;
    const asked = vi.fn(() => new Promise((ok) => { answer = () => ok({ ok: true, json: async () => ({ redemptions: [bon('2099-01-24T23:00:00.000Z')] }) }); }));
    vi.stubGlobal('fetch', asked);
    initNative();
    await vi.waitFor(() => expect(asked).toHaveBeenCalled());
    const off = setBons(false);
    answer();
    expect(await off).toBe(false);
    expect(bonsOn()).toBe(false);
    expect(names(calls).filter((n) => /cancel|schedule/.test(n)).at(-1)).toBe('LocalNotifications.cancel');
  });
  it('autre compte : les rappels du précédent sont annulés, même hors ligne', async () => {
    fakeStorage(); fakePage('ios');
    const calls = fakeCapacitor();
    localStorage.setItem('wc:app:bons', `${Date.now()} ancien`);
    vi.stubGlobal('fetch', async () => { throw new Error('hors ligne'); });
    initNative();
    await vi.waitFor(() => expect(calls.some(([n, a]) => n === 'LocalNotifications.cancel' && (a as any).notifications[0].id === 1200)).toBe(true));
    expect(names(calls)).not.toContain('LocalNotifications.schedule');
  });
});

describe('arrête-toi pour un café', () => {
  /** Coque iPhone : le plugin Nearby en plus, `on` = ce que répond arm(). */
  const withNearby = (on: boolean) => {
    fakePage('ios');
    const calls = fakeCapacitor();
    (globalThis as any).Capacitor.Plugins.Nearby = {
      arm: (a: unknown) => { calls.push(['Nearby.arm', a]); return Promise.resolve({ on }); },
      disarm: () => { calls.push(['Nearby.disarm']); return Promise.resolve(); },
    };
    return calls;
  };
  const armed = (calls: Call[]) => calls.filter(([n]) => n.startsWith('Nearby.'));

  it('activé puis coupé : armé avec demande au système, retenu, puis oublié', async () => {
    fakeStorage();
    const calls = withNearby(true);
    expect(nearbyOn()).toBe(false);
    expect(await setNearby(true)).toBe(true);
    expect(nearbyOn()).toBe(true);
    expect(await setNearby(false)).toBe(false);
    expect(nearbyOn()).toBe(false);
    expect(calls).toEqual([['Nearby.arm', { ask: true }], ['Nearby.disarm']]);
  });
  it('refus du système, ou coque sans le plugin (Android) : reste coupé', async () => {
    fakeStorage();
    withNearby(false);
    expect(await setNearby(true)).toBe(false);
    fakeCapacitor();
    expect(await setNearby(true)).toBe(false);
    expect(nearbyOn()).toBe(false);
  });
  it('réarmement silencieux : panne ou autorisation retirée = choix conservé ; refus sur un geste = éteint', async () => {
    fakeStorage();
    localStorage.setItem('wc:app:nearby', '1');
    withNearby(false);
    (globalThis as any).Capacitor.Plugins.Nearby.arm = () => Promise.reject(new Error('réseau'));
    expect(await setNearby(true, false)).toBe(true);
    withNearby(false); // autorisation retirée, réarmement silencieux : le choix reste, pour reprendre seul ; un geste du membre, lui, coupe
    expect(await setNearby(true, false)).toBe(true);
    expect(await setNearby(true)).toBe(false);
    expect(nearbyOn()).toBe(false);
  });
  it('réarmé en silence une fois par quart d’heure au plus, jamais s’il est coupé ; aussitôt après une visite confirmée', async () => {
    fakeStorage();
    const calls = withNearby(true);
    fakePage('ios');
    initNative();
    expect(armed(calls)).toEqual([]);
    localStorage.setItem('wc:app:nearby', String(Date.now() - 16 * 6e4));
    const { on } = fakePage('ios');
    initNative();
    await vi.waitFor(() => expect(armed(calls)).toEqual([['Nearby.arm', { ask: false }]]));
    await new Promise((r) => setTimeout(r));
    on.visibilitychange({}); // de retour dans l'app moins d'un quart d'heure après
    await new Promise((r) => setTimeout(r));
    expect(armed(calls)).toHaveLength(1);
    on['wc:haptic']({ detail: 'checkin', preventDefault: () => {} });
    await vi.waitFor(() => expect(armed(calls)).toHaveLength(2));
  });
  it('autre compte : les messages du précédent sont retirés avant de réarmer', async () => {
    fakeStorage();
    const calls = withNearby(true);
    localStorage.setItem('wc:app:nearby', String(Date.now()));
    localStorage.setItem('wc:app:nearby-me', 'ancien');
    fakePage('ios');
    initNative();
    await vi.waitFor(() => expect(names(armed(calls))).toEqual(['Nearby.disarm', 'Nearby.arm']));
  });
  it('essai : une vraie notification dans 10 secondes, avec un lien ; faux si le système refuse', async () => {
    const calls = fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display: 'granted' }) } });
    expect(await testNotification('https://wheres.coffee/fr/belgique/liege/mapa/')).toBe(true);
    const sent = (calls.find(([n]) => n === 'LocalNotifications.schedule')![1] as any).notifications[0];
    expect(sent.extra.url).toBe('https://wheres.coffee/fr/belgique/liege/mapa/');
    expect(+sent.schedule.at - Date.now()).toBeGreaterThan(8000);
    fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display: 'denied' }) } });
    expect(await testNotification()).toBe(false);
  });
  it('diagnostic : dit d’abord ce qui bloque vraiment, rien si tout va bien', () => {
    const ok = { notifications: true, lockScreen: true, location: true, precise: true, armedAt: 1, failed: 0, quiet: 0, cafes: [{ name: 'Mapa', url: '' }] };
    expect(nearbyProblem(ok)).toBe('');
    expect(nearbyProblem({ ...ok, notifications: false, location: false })).toContain('notifications sont coupées');
    expect(nearbyProblem({ ...ok, precise: false })).toContain('Position exacte');
    expect(nearbyProblem({ ...ok, lockScreen: false })).toContain('écran verrouillé');
    expect(nearbyProblem({ ...ok, failed: 2 })).toContain('2 cafés sur 3');
    expect(nearbyProblem({ ...ok, cafes: [] })).toContain('Aucun café');
  });
  it('notification touchée : ouvre la fiche du café, ignore toute autre adresse', () => {
    let tap: (e: any) => void = () => {};
    fakeCapacitor({ LocalNotifications: { addListener: (_, f) => { tap = f; } } });
    fakePage('ios');
    initNative();
    tap({ notification: { id: 1001 } }); // le rappel du week-end n'a pas d'adresse
    tap({ notification: { extra: { url: 'https://evil.invalid/' } } });
    expect(location.href).toBe('');
    tap({ notification: { extra: { url: 'https://wheres.coffee/fr/belgique/liege/mapa/' } } });
    expect(location.href).toBe('/fr/belgique/liege/mapa/');
  });
});

describe('initNative', () => {
  it('hors de l’app : aucun appel, aucun écouteur', () => {
    const calls = fakeCapacitor();
    const { on } = fakePage();
    initNative();
    expect(calls).toEqual([]);
    expect(on).toEqual({});
  });
  it('barre d’état Crema à texte sombre, splash masqué', () => {
    const calls = fakeCapacitor();
    fakePage('ios');
    initNative();
    expect(calls).toContainEqual(['StatusBar.setStyle', { style: 'LIGHT' }]);
    expect(calls).toContainEqual(['StatusBar.setBackgroundColor', { color: '#F5EDDA' }]);
    expect(names(calls)).toContain('SplashScreen.hide');
  });
  it('bouton retour Android : history.back() s’il y a un historique, sinon on quitte', () => {
    const handlers: Record<string, (e: any) => void> = {};
    const calls = fakeCapacitor({ App: { addListener: (name, f) => { handlers[name] = f; } } });
    fakePage('android');
    initNative();
    handlers.backButton({ canGoBack: true });
    expect(history.back).toHaveBeenCalledTimes(1);
    expect(names(calls)).not.toContain('App.exitApp');
    handlers.backButton({ canGoBack: false });
    expect(history.back).toHaveBeenCalledTimes(1);
    expect(names(calls)).toContain('App.exitApp');
  });
  it('appUrlOpen : navigue pour une URL du site, ignore le reste', () => {
    const handlers: Record<string, (e: any) => void> = {};
    fakeCapacitor({ App: { addListener: (name, f) => { handlers[name] = f; } } });
    fakePage('ios');
    initNative();
    handlers.appUrlOpen({ url: 'https://evil.invalid/fr/carte/' });
    expect(location.href).toBe('');
    handlers.appUrlOpen({ url: 'https://wheres.coffee/fr/carte/?q=liege' });
    expect(location.href).toBe('/fr/carte/?q=liege');
  });
  it('partage : repli sur le plugin Share quand navigator.share n’existe pas, jamais par-dessus le vrai', async () => {
    const calls = fakeCapacitor();
    fakePage('android');
    initNative();
    await navigator.share({ title: 'Liège complétée', url: 'https://wheres.coffee/fr/' });
    expect(calls).toContainEqual(['Share.share', { title: 'Liège complétée', url: 'https://wheres.coffee/fr/' }]);

    fakePage('ios');
    const real = vi.fn();
    vi.stubGlobal('navigator', { share: real });
    initNative();
    expect(navigator.share).toBe(real);
  });
  it('wc:haptic : l’app répond et annule l’événement ; like et onglet au clic', () => {
    const calls = fakeCapacitor();
    const { on } = fakePage('ios');
    initNative();
    const preventDefault = vi.fn();
    on['wc:haptic']({ detail: 'sticker', preventDefault });
    expect(preventDefault).toHaveBeenCalled();
    const target = (match: string) => ({ target: { closest: (s: string) => (s === match ? {} : null) } });
    on.click(target('.like-btn'));
    on.click(target('[data-tabbar] .tab'));
    on.click(target('.ailleurs'));
    expect(calls.filter(([n]) => n.startsWith('Haptics.'))).toEqual([['Haptics.impact', { style: 'HEAVY' }], ['Haptics.impact', { style: 'LIGHT' }], ['Haptics.impact', { style: 'LIGHT' }]]);
  });
  it('onglet déjà affiché : remonte en haut sans recharger ; un autre onglet navigue', () => {
    fakeCapacitor();
    const { on } = fakePage('ios');
    vi.stubGlobal('location', { href: 'https://wheres.coffee/fr/explore/', origin: 'https://wheres.coffee', pathname: '/fr/explore/' });
    vi.stubGlobal('matchMedia', () => ({ matches: false }));
    const scrollTo = vi.fn();
    vi.stubGlobal('scrollTo', scrollTo);
    initNative();
    const tap = (href: string) => {
      const e = { target: { closest: (s: string) => (s === '[data-tabbar] .tab' ? { href } : null) }, preventDefault: vi.fn(), defaultPrevented: false };
      on.click(e);
      return e.preventDefault.mock.calls.length;
    };
    expect(tap('https://wheres.coffee/fr/explore/')).toBe(1);
    expect(scrollTo).toHaveBeenCalledWith({ top: 0, behavior: 'smooth' });
    expect(tap('https://wheres.coffee/fr/carte/')).toBe(0);
    expect(scrollTo).toHaveBeenCalledTimes(1);
  });
  it('lien touché : reste « appuyé » jusqu’à la page suivante, relâché au retour ; jamais pour un lien qui ne change pas de page', () => {
    fakeCapacitor();
    const { on, going } = fakePage('ios');
    vi.stubGlobal('location', { href: 'https://wheres.coffee/fr/explore/', origin: 'https://wheres.coffee', pathname: '/fr/explore/' });
    initNative();
    const tap = (a: object, defaultPrevented = false) => {
      const link = { origin: 'https://wheres.coffee', pathname: '/fr/classement/', target: '', dataset: {} as Record<string, string>, ...a };
      on.click({ target: { closest: (s: string) => (s === 'a[href]' ? link : null) }, defaultPrevented });
      return 'going' in link.dataset;
    };
    expect(tap({})).toBe(true);
    expect(tap({ origin: 'https://maps.apple.com' })).toBe(false); // sort de l'app
    expect(tap({ target: '_blank' })).toBe(false);
    expect(tap({ pathname: '/fr/explore/' })).toBe(false); // ancre ou filtre de la même page
    expect(tap({}, true)).toBe(false); // un composant a pris le clic (visionneuse, retour)
    going.push({ dataset: { going: '' } });
    on.pageshow({});
    expect(going[0].dataset).toEqual({});
  });
  it('interrupteur du rappel : reflète l’état retenu, revient en arrière et explique si le système refuse', async () => {
    fakeStorage();
    fakeCapacitor({ LocalNotifications: { requestPermissions: () => Promise.resolve({ display: 'denied' }) } });
    let change = async () => {};
    const sw = { checked: true, addEventListener: (_: string, f: () => void) => { change = f as typeof change; } };
    const { msg } = fakePage('ios', sw);
    initNative();
    expect(sw.checked).toBe(false); // coupé par défaut
    sw.checked = true;
    await change();
    expect(sw.checked).toBe(false);
    expect(msg.textContent).toMatch(/réglages de ton téléphone/);
  });
});

describe('position par la coque iPhone', () => {
  const withPosition = (position: (a: any) => Promise<unknown>) => {
    const calls = fakeCapacitor();
    (globalThis as any).Capacitor.Plugins.Nearby = { position, askLocation: () => { calls.push(['Nearby.askLocation']); return Promise.resolve({ on: true }); } };
    fakePage('ios');
    fakeStorage();
    initNative();
    return calls;
  };
  const read = (options?: PositionOptions) => new Promise<any>((ok) => navigator.geolocation.getCurrentPosition((p) => ok(p.coords), ok, options));

  it('lue par la coque, sans rien demander à l’ouverture', async () => {
    const asked: unknown[] = [];
    const calls = withPosition((a) => { asked.push(a); return Promise.resolve({ lat: 50.64, lon: 5.57, accuracy: 12 }); });
    expect(names(calls)).not.toContain('Nearby.askLocation');
    expect(await read()).toEqual({ latitude: 50.64, longitude: 5.57, accuracy: 12 });
    await read({ enableHighAccuracy: true });
    expect(asked).toEqual([{ precise: false }, { precise: true }]);
  });
  it('mêmes codes d’erreur que le navigateur : 1 refusée, 2 sinon', async () => {
    withPosition(() => Promise.reject({ code: '1', message: 'Position refusée' }));
    expect((await read()).code).toBe(1);
    withPosition(() => Promise.reject(new Error('panne')));
    expect((await read()).code).toBe(2);
  });
  it('coque sans cette méthode : la géolocalisation du navigateur reste', () => {
    fakeCapacitor();
    fakePage('ios');
    initNative();
    expect('geolocation' in navigator).toBe(false);
  });
});

describe('collection donnée à l’iPhone', () => {
  const visit = async (pathname: string, stored: Record<string, string> = {}) => {
    const saved: unknown[] = [];
    fakeCapacitor();
    (globalThis as any).Capacitor.Plugins.Stickers = { save: (a: unknown) => { saved.push(a); return Promise.resolve(); } };
    const { on, screen } = fakePage('ios');
    fakeStorage();
    const session = new Map(Object.entries(stored));
    vi.stubGlobal('sessionStorage', { getItem: (k: string) => session.get(k) ?? null, setItem: (k: string, v: string) => session.set(k, v), removeItem: (k: string) => session.delete(k) });
    vi.stubGlobal('location', { ...globalThis.location, pathname, href: `https://wheres.coffee${pathname}`, origin: 'https://wheres.coffee' });
    vi.stubGlobal('fetch', async () => new Response('{"total":1}'));
    initNative();
    await new Promise((r) => setTimeout(r));
    /** L'écran suivant, dans le même document. */
    const next = async (path: string) => { location.pathname = path; screen.main = { closest: () => screen.main }; on['astro:after-swap']({}); await new Promise((r) => setTimeout(r)); };
    return { saved, session, next, on };
  };
  const done = { 'wc:stickers-synced': '1' };
  it('à l’ouverture puis sur le passeport, pas à chaque page', async () => {
    expect((await visit('/fr/')).saved).toEqual([{ json: '{"total":1}' }]);
    expect((await visit('/fr/explore/', done)).saved).toEqual([]);
    expect((await visit('/fr/passport/', done)).saved).toHaveLength(1);
  });
  it('après un tampon, un sticker ou un secret gagné ; pas après un simple toucher', async () => {
    for (const [detail, n] of [['checkin', 1], ['sticker', 1], ['secret', 1], ['like', 0], ['tab', 0]] as const) {
      const { saved, on } = await visit('/fr/explore/', done);
      on['wc:haptic']({ detail, preventDefault: () => {} });
      await new Promise((r) => setTimeout(r));
      expect(saved, detail).toHaveLength(n);
    }
  });
  it('connexion et déconnexion : la page suivante resynchronise', async () => {
    for (const p of ['/fr/connexion/', '/fr/profil/parametres/']) {
      const { saved, session } = await visit(p, done);
      expect(saved).toEqual([]);
      expect(session.size).toBe(0);
    }
  });
  it('sans rechargement non plus : le passeport ouvert ensuite redonne la collection, Explorer pas', async () => {
    const { saved, next } = await visit('/fr/', done);
    await next('/fr/explore/');
    expect(saved).toHaveLength(0);
    await next('/fr/passport/');
    expect(saved).toHaveLength(1);
  });
});

it('le départ d’un membre emporte ses notifications (forgetMember, prouvé par mobile/ios/tests/depart-test.swift)', () => {
  expect(routeur.match(/func forgetMember\(\) \{[\s\S]*?\n    \}/)?.[0]).toContain('reminders.forget()');
});

it('un lien d’un texte passe par le routeur, et les cafés visités suivent le membre (prouvé par mobile/ios/tests/routeur-test.swift)', () => {
  const swift = import.meta.glob<string>('../../mobile/ios/App/App/{Reading/TextPageView,Map/CarteView,Club/CityView,Passport/PassportModel}.swift', { query: '?raw', import: 'default', eager: true });
  const [ville, carte, passeport, texte] = Object.keys(swift).sort().map((f) => swift[f]);
  expect(texte).toMatch(/OpenURLAction \{ url in[\s\S]*?router\.visit\(url\)/);
  expect(carte).toContain('.task(id: [active && signedIn ? 1 : 0, passport.life])');
  // Un autre membre : vidé tout de suite, relu (forget() avance aussi `round`), et la réponse demandée pour l'ancien est jetée.
  expect(ville).toContain('.onReceive(router.passport.$life.dropFirst()) { _ in seen = nil }');
  expect(ville).toMatch(/\.task\(id: \[active, router\.signedIn, router\.rereads, round\][\s\S]*?\.onReceive\(router\.passport\.\$round\.dropFirst\(\)\) \{ round = \$0 \}/);
  expect(ville).toContain('guard life == router.passport.life');
  expect(passeport).toMatch(/func forget\(\) \{\n\s*life \+= 1; round \+= 1/);
});

it('un tampon confirmé après l’arrivée d’un autre membre ne lui met ni rond ni sticker', () => {
  const code = Object.values(import.meta.glob<string>('../../mobile/ios/App/App/StampSheet.swift', { query: '?raw', import: 'default', eager: true }))[0];
  expect(code).toMatch(/let got = Stamp\.Ticket\(body\) \{\n\s*guard life == router\.passport\.life else \{ return flow\.finished\(\) \}/);
  expect(code).toContain('if case .recorded = found, life == router.passport.life { router.store.visited(');
});

describe('app iPhone : pour qui elle écrit', () => {
  const swift = import.meta.glob<string>('../../mobile/ios/App/App/**/*.swift', { query: '?raw', import: 'default', eager: true });
  const file = (name: string) => Object.entries(swift).find(([f]) => f.endsWith(`/${name}`))![1];
  it('tout envoi passe par SiteSend.swift, qui dit pour quel membre (x-wc-who)', () => {
    const posting = Object.entries(swift).filter(([, code]) => /method:\s*['"]POST|\.open\(\s*['"]POST/.test(code)).map(([f]) => f.split('/').pop());
    expect(posting).toEqual(['SiteSend.swift']);
    expect(file('SiteSend.swift')).toMatch(/open\('POST', path\);[^\n]*\n\s*if \(who !== null\) x\.setRequestHeader\('x-wc-who', who\);/);
    expect(file('SiteSend.swift')).toContain('await disowned(who)');
  });
  it('« Compte ouvert » annule la demande de tampon en route, et une session expirée garde les brouillons', () => {
    expect(file('Router+Account.swift')).toMatch(/func presentLogin\(\) \{\n[^\n]*\n\s*stampAsk \+= 1/);
    expect(file('StampSheet.swift')).toMatch(/func reopenStamp[\s\S]*?let mine = stampAsk[\s\S]*?guard mine == stampAsk, sheet == nil/);
    expect(file('NativeRoot.swift')).toMatch(/func learned\([^\n]*\n\s*if signedIn == false, !left \{ write\.lapse\(\) \}/);
    expect(file('LoginSheet.swift')).toContain('.onAppear { model.told() }');
  });
});
