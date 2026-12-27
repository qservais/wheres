import { afterEach, describe, expect, it, vi } from 'vitest';
import { bindTour } from '../../src/scripts/coffee-tour';

// Le choix du prochain café et l'affichage sont côté iPhone : mobile/scripts/tour-test.swift.
const PATH = '/fr/belgique/liege/quartier/centre-carre/';
const HOUR = 36e5;
const flush = () => new Promise((r) => setTimeout(r));

/** L'app sur la page du tour : trois cafés a, b, c. `server` = mon passeport vu du serveur ; `phone` = ce qu'a reçu l'iPhone ; `cards` = les cartes du tour, avec leurs horaires. */
function open({ me = 'moi', at = PATH, saved, on = true, seen = [] as string[], online = true, cards = [] as { hours?: object; seen?: boolean }[] }: { me?: string; at?: string; saved?: object; on?: boolean; seen?: string[]; online?: boolean; cards?: { hours?: object; seen?: boolean }[] } = {}) {
  const server = { seen, online, signedIn: true, gate: Promise.resolve() };
  const phone: [string, any?][] = [];
  const store = new Map<string, string>(saved ? [['wc:app:tour', JSON.stringify(saved)]] : []);
  vi.stubGlobal('localStorage', { getItem: (k: string) => store.get(k) ?? null, setItem: (k: string, v: string) => void store.set(k, v), removeItem: (k: string) => void store.delete(k) });
  vi.stubGlobal('fetch', async () => {
    if (!server.online) throw new TypeError('hors ligne');
    const body = server.signedIn ? Object.fromEntries(['a', 'b', 'c', 'd'].map((id) => [id, server.seen.includes(id) ? { seen: true } : {}])) : {};
    await server.gate;
    return Response.json({ cafes: body });
  });
  let click = async () => {};
  const btn = { textContent: '', disabled: false, addEventListener: (_: string, f: () => Promise<void>) => { click = f; } }, msg = { textContent: '' }, pop = { shown: 0, isConnected: true, showModal() { if (!pop.isConnected) throw new Error('InvalidStateError'); pop.shown++; } };
  const main = { closest: () => main, querySelectorAll: () => cards.map((c) => ({ dataset: c.hours ? { hours: JSON.stringify(c.hours) } : {}, querySelector: () => (c.seen ? {} : null) })) };
  const box = { hidden: true, warned: false, toggleAttribute: (_: string, on: boolean) => { box.warned = on; }, dataset: { path: PATH, label: 'Centre / Carré', ids: 'a b c' }, closest: () => main, querySelector: (s: string) => (s === 'button' ? btn : s === 'dialog' ? pop : msg) };
  const label = { textContent: '' }, pill = { href: '', on: false, closest: () => main, querySelector: () => label, toggleAttribute: (_: string, on: boolean) => { pill.on = on; } };
  vi.stubGlobal('location', { pathname: at });
  const doc = Object.assign(new EventTarget(), { visibilityState: 'visible', querySelectorAll: (s: string) => (s === 'main' ? [main] : s === '[data-tour-live]' ? [pill] : [box]) });
  vi.stubGlobal('document', doc);
  bindTour({
    start: async (a) => { phone.push(['start', a]); return { on }; },
    update: async (a) => { phone.push(['update', a]); },
    end: async () => { phone.push(['end']); },
  }, () => me);
  const session = () => JSON.parse(store.get('wc:app:tour') ?? 'null');
  const visit = async (...ids: string[]) => { server.seen = [...server.seen, ...ids]; doc.dispatchEvent(new Event('wc:visit')); await flush(); };
  return { server, phone, box, btn, msg, pop, pill, label, session, visit, doc, tap: () => click() };
}
const running = (over = {}) => ({ me: 'moi', path: PATH, ids: ['a', 'b', 'c'], at: Date.now() - HOUR, ...over });
afterEach(() => { vi.unstubAllGlobals(); vi.useRealTimers(); });

describe('Coffee Tour', () => {
  it('rien ne commence tout seul ; le bouton apparaît dans l’app', async () => {
    const t = open();
    await flush();
    expect(t.phone).toEqual([['end']]); // une activité orpheline serait retirée
    expect([t.box.hidden, t.btn.textContent, t.session()]).toEqual([false, 'Commencer', null]);
  });
  it('début : ordre de marche, cafés déjà visités, compte retenu ; puis arrêt', async () => {
    const t = open({ seen: ['b', 'd'] });
    await t.tap();
    const start = t.phone.at(-1)!;
    expect(start).toEqual(['start', { label: 'Centre / Carré', path: PATH, ids: ['a', 'b', 'c'], seen: ['b'], until: t.session().at + 8 * HOUR }]);
    expect(t.session()).toMatchObject({ me: 'moi', path: PATH });
    expect(t.btn.textContent).toBe('Arrêter');
    expect([t.pop.shown, t.msg.textContent]).toEqual([1, '']); // le départ s'annonce dans une carte au centre de l'écran, pas sous le bouton
    await t.tap();
    expect(t.pop.shown).toBe(1); // l'arrêt n'annonce rien
    expect(t.phone.at(-1)).toEqual(['end']);
    expect([t.session(), t.btn.textContent]).toEqual([null, 'Commencer']);
  });
  it('écran quitté pendant le départ : le tour est lancé, sans carte ni message d’échec', async () => {
    const t = open();
    t.pop.isConnected = false;
    await t.tap();
    expect([t.session() !== null, t.pop.shown, t.msg.textContent, t.btn.disabled]).toEqual([true, 0, '', false]);
  });
  it('activités en direct coupées, ou hors ligne : pas de tour, et on dit pourquoi', async () => {
    const off = open({ on: false });
    await off.tap();
    expect([off.session(), off.btn.disabled]).toEqual([null, false]);
    expect(off.msg.textContent).toContain('activités en direct');
    expect(off.pop.shown).toBe(0);
    const lost = open({ online: false });
    await lost.tap();
    expect(lost.phone.map(([n]) => n)).not.toContain('start');
    expect(lost.msg.textContent).toContain('connexion');
    expect(lost.pop.shown).toBe(0);
  });
  it('adresses fermées pour aujourd’hui : dit au premier geste, parti au second ; rien à dire, départ direct', async () => {
    vi.useFakeTimers({ toFake: ['Date'], now: new Date('2026-12-22T13:00:00+01:00') }); // mardi
    const day = (d: number, opens = '08:00') => ({ hours: { h: [[d, opens, '22:00']], x: [] } });
    const cards = [day(1), day(0), {}]; // ouverte, fermée le mardi, fermée pour un temps
    const t = open({ cards });
    await t.tap();
    expect([t.msg.textContent, t.btn.textContent, t.box.warned, t.btn.disabled]).toEqual(['2 adresses du tour sont fermées pour aujourd’hui. Tu peux commencer et finir une autre fois.', 'Commencer quand même', true, false]);
    expect([t.session(), t.pop.shown, t.phone.map(([n]) => n)]).toEqual([null, 0, ['end']]);
    await t.tap();
    expect(t.phone.at(-1)![0]).toBe('start');
    expect([t.msg.textContent, t.btn.textContent, t.box.warned, t.pop.shown]).toEqual(['', 'Arrêter', false, 1]);
    await t.tap(); // arrêté : l'avertissement se redit au prochain départ
    await t.tap();
    expect([t.btn.textContent, t.session()]).toEqual(['Commencer quand même', null]);
    const left = open({ cards }); // écran quitté : rien ne l'attend au retour
    await left.tap();
    left.doc.dispatchEvent(new Event('astro:after-swap'));
    expect([left.msg.textContent, left.btn.textContent, left.box.warned]).toEqual(['', 'Commencer', false]);
    const fine = open({ cards: [day(1), day(1, '17:00'), { ...day(0), seen: true }] }); // ouvre plus tard, ou déjà dans le passeport
    await fine.tap();
    expect([fine.pop.shown, fine.msg.textContent, fine.btn.textContent]).toEqual([1, '', 'Arrêter']);
  });
  it('visite acceptée : la progression avance aussitôt ; dernier café : le tour finit', async () => {
    const t = open({ saved: running(), seen: ['a'] });
    await flush();
    await t.visit('b');
    expect(t.phone.map(([n, a]) => [n, a.seen])).toEqual([['update', ['a']], ['update', ['a', 'b']]]);
    expect(t.session()).not.toBeNull();
    await t.visit('c');
    expect(t.phone.at(-1)![1].seen).toEqual(['a', 'b', 'c']);
    expect([t.session(), t.btn.textContent]).toEqual([null, 'Commencer']);
  });
  it('pastille « Tour en cours » : sur les autres écrans, à jour, ramène au tour, et disparaît avec lui', async () => {
    const t = open({ at: '/fr/explore/', saved: running(), seen: ['a'] });
    await flush();
    expect([t.pill.on, t.label.textContent, t.pill.href]).toEqual([true, 'Tour en cours · 1/3', `${PATH}#list-title`]);
    await t.visit('b');
    expect(t.label.textContent).toBe('Tour en cours · 2/3');
    await t.visit('c');
    expect(t.pill.on).toBe(false);
  });
  it('pastille : absente sur la page du tour, sans tour, et pour un autre compte', async () => {
    for (const over of [{ saved: running() }, { at: '/fr/explore/' }, { at: '/fr/explore/', me: 'autre', saved: running() }]) {
      const t = open(over);
      await flush();
      expect(t.pill.on).toBe(false);
    }
  });
  it('app tuée puis rouverte : le tour reprend, sans second départ', async () => {
    const t = open({ saved: running(), seen: ['a'] });
    await flush();
    expect(t.phone.map(([n]) => n)).toEqual(['update']);
    expect(t.btn.textContent).toBe('Arrêter');
  });
  it.each([['déconnexion', '', {}], ['autre compte', 'autre', {}], ['expiration', 'moi', { at: Date.now() - 8 * HOUR }]])('%s : le tour s’arrête', async (_, me, over) => {
    const t = open({ me, saved: running(over) });
    await flush();
    expect([t.phone, t.session()]).toEqual([[['end']], null]);
  });
  it('hors ligne ou session refusée par le serveur : l’activité garde son dernier état', async () => {
    const t = open({ saved: running(), online: false });
    await flush();
    Object.assign(t.server, { online: true, signedIn: false });
    await t.visit('a');
    expect(t.phone).toEqual([]);
    expect(t.session()).not.toBeNull();
  });
  it('arrêté pendant une lecture : la réponse tardive ne touche plus l’iPhone', async () => {
    const t = open({ saved: running() });
    await flush();
    let release = () => {};
    t.server.gate = new Promise<void>((ok) => { release = ok; });
    const late = t.visit('a');
    await t.tap();
    release();
    await late;
    await flush();
    expect(t.phone.map(([n]) => n)).toEqual(['update', 'end']);
  });
  it('deux visites pendant une lecture : relu une fois de plus, l’iPhone finit à jour', async () => {
    const t = open({ saved: running() });
    await flush();
    let release = () => {};
    t.server.gate = new Promise<void>((ok) => { release = ok; });
    const visits = [t.visit('a'), t.visit('b')];
    release();
    await Promise.all(visits);
    await flush();
    expect(t.phone.at(-1)![1].seen).toEqual(['a', 'b']);
  });
});
