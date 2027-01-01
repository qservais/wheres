import type { AstroCookies } from 'astro';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { manies, type MonthVisit } from '../../src/domain/manies';
import { habituel, moment } from '../../src/domain/accueil';
import { DHAB_COOKIE, masquee } from '../../src/lib/comme-dhab';
import { commeDhab, intentions, suggestion, type Cafe, type Visit } from '../../src/lib/habitudes';
import { feries } from '../../src/lib/jours-feries';
import { dayChoices, dayLine, holidayNote, lieuDe, local, nextOpening, opensOn, statusAt, todayNotice, tourClosed, type Times } from '../../src/lib/open-status';
import { presPick } from '../../src/lib/pres';
import { backCopy, backState } from '../../src/lib/rebonjour';
import { keepOpenStatus } from '../../src/scripts/open-status';

// Villes fictives dans d'autres fuseaux, téléphone et serveur restés ailleurs. Le 15/12/2026 à 23 h 30 UTC, il est mercredi 0 h 30 à Bruxelles,
// mardi 18 h 30 à New York (UTC-5) et mercredi 8 h 30 à Tokyo (UTC+9).
const NY = 'America/New_York', TOKYO = 'Asia/Tokyo', SOIR = new Date('2026-12-15T23:30:00Z');
const tous = (o: string, c: string, more: Partial<Times> = {}): Times => ({ h: [0, 1, 2, 3, 4, 5, 6].map((d) => [d, o, c]), x: [], ...more });
const dit = (t: Times, now: Date | string) => statusAt(t, new Date(now)).text;

describe('ce que porte la charge utile', () => {
  it('rien pour Bruxelles et la Belgique ; le fuseau et le pays ailleurs', () => {
    expect(lieuDe({ timezone: 'Europe/Brussels', countrySlug: 'belgique' })).toEqual({});
    expect(lieuDe({ timezone: 'Europe/Amsterdam', countrySlug: 'pays-bas' })).toEqual({ tz: 'Europe/Amsterdam', pays: 'pays-bas' });
    expect(lieuDe(null)).toEqual({});
  });
  it('le jour civil diffère au même instant', () => {
    expect([local(SOIR).day, local(SOIR, NY).day, local(SOIR, TOKYO).day]).toEqual(['2026-12-16', '2026-12-15', '2026-12-16']);
    expect([local(SOIR, NY).min, local(SOIR, TOKYO).min]).toEqual([18 * 60 + 30, 8 * 60 + 30]);
  });
});

describe('statut à l’heure de la ville', () => {
  it('ouvert ici, fermé là, au même instant et aux mêmes horaires', () => {
    expect(dit(tous('08:00', '18:00'), SOIR)).toBe('Fermé · Rouvre à 8\u202Fh');
    expect(dit(tous('08:00', '18:00', { tz: NY }), SOIR)).toBe('Fermé · Rouvre demain à 8\u202Fh');
    expect(dit(tous('08:00', '18:00', { tz: TOKYO }), SOIR)).toBe('Ouvert jusqu’à 18\u202Fh');
    expect(dit(tous('08:00', '19:00', { tz: NY }), SOIR)).toBe('Ferme dans 30 min');
  });
  it('bar après minuit : la veille est celle de la ville', () => {
    const bar = { h: [[1, '18:00', '02:00']], x: [], tz: NY } as Times; // le mardi seulement
    expect(dit(bar, '2026-12-16T06:30:00Z')).toBe('Ferme dans 30 min'); // mercredi 1 h 30 à New York
    expect(dit(bar, '2026-12-16T07:30:00Z')).toBe('Fermé · Rouvre mardi');
    expect(dit({ ...bar, tz: TOKYO }, '2026-12-15T16:00:00Z')).toBe('Ouvert jusqu’à 2\u202Fh'); // mercredi 1 h à Tokyo
  });
  it('changement d’heure : New York avance le 14/03/2027, Bruxelles le 28', () => {
    const t = tous('08:00', '18:00', { tz: NY });
    expect(dit(t, '2027-03-13T12:30:00Z')).toBe('Fermé · Rouvre à 8\u202Fh'); // 7 h 30, UTC-5
    expect(dit(t, '2027-03-14T12:30:00Z')).toBe('Ouvert jusqu’à 18\u202Fh'); // 8 h 30, UTC-4
    expect(dit(tous('08:00', '18:00'), '2027-03-14T06:30:00Z')).toBe('Fermé · Rouvre à 8\u202Fh'); // Bruxelles est encore à UTC+1
    // Retour à l'heure d'hiver à New York, le 07/11/2027 : 12 h 30 UTC redevient 7 h 30.
    expect(dit(t, '2027-11-06T12:30:00Z')).toBe('Ouvert jusqu’à 18\u202Fh');
    expect(dit(t, '2027-11-07T12:30:00Z')).toBe('Fermé · Rouvre à 8\u202Fh');
  });
  it('jour particulier, ligne d’un jour, tour et prochaine ouverture au jour de la ville', () => {
    const t = tous('08:00', '18:00', { tz: NY, x: [['2026-12-15', '', '']] });
    expect(todayNotice(t, SOIR)).toMatchObject({ day: '2026-12-15', text: 'Fermé aujourd’hui', more: 'Rouvre demain à 8\u202Fh' });
    expect(todayNotice({ ...t, tz: TOKYO }, SOIR)).toBeNull();
    expect(dayLine(t, '2026-12-15', SOIR).group).toBe('closed');
    expect(dayLine(tous('08:00', '18:00', { tz: TOKYO }), '2026-12-16', SOIR).group).toBe('now');
    expect(tourClosed([{ seen: false, times: t }, { seen: false, times: tous('08:00', '18:00', { tz: TOKYO }) }], SOIR)).toEqual({ left: 2, closed: 1 });
    expect(nextOpening([{ item: 'a', times: tous('08:00', '18:00', { tz: NY }) }], SOIR)).toMatchObject({ tomorrow: '2026-12-16', demain: 1, first: { text: 'Rouvre demain à 8\u202Fh' } });
  });
  it('« À deux pas » : seulement ce qui est ouvert dans la ville', () => {
    const p = { lat: 1, lon: 1, name: 'A', href: '/', bon: false, ends: null };
    expect(presPick([{ ...p, hours: tous('08:00', '18:00', { tz: NY }) }], p, SOIR)).toBeNull();
    expect(presPick([{ ...p, hours: tous('08:00', '18:00', { tz: TOKYO }) }], p, SOIR)?.p.name).toBe('A');
  });
});

describe('fériés du pays', () => {
  const midi = (day: string) => new Date(`${day}T11:00:00Z`), nl = { tz: 'Europe/Amsterdam', pays: 'pays-bas' };
  it('un férié belge ne compte pas ailleurs', () => {
    expect(dit(tous('08:00', '18:00'), midi('2027-07-21'))).toBe('Horaires à confirmer');
    for (const pays of ['pays-bas', 'japon']) expect(dit(tous('08:00', '18:00', { ...nl, pays }), midi('2027-07-21')), pays).toContain('Ouvert');
    expect(holidayNote('2027-07-21', 'pays-bas')).toBe('');
  });
  it('fête du Roi à Maastricht : le 27 avril, ou le 26 quand le 27 est un dimanche', () => {
    expect(opensOn(tous('08:00', '18:00', nl), '2027-04-27')).toBe(false);
    expect(dit(tous('08:00', '18:00', nl), midi('2027-04-27'))).toBe('Horaires à confirmer');
    expect(dit(tous('08:00', '18:00'), midi('2027-04-27'))).toContain('Ouvert');
    expect(holidayNote('2027-04-27', 'pays-bas')).toMatch(/^Fête du Roi/);
    const roi = (y: number) => feries(y, 'pays-bas').find(([, n]) => n === 'fête du Roi')![0];
    expect([2025, 2027, 2031].map(roi)).toEqual(['2025-04-26', '2027-04-27', '2031-04-26']);
  });
  it('liste néerlandaise, dans l’ordre ; le 5 mai reste « à confirmer », une annonce du café l’emporte', () => {
    expect(feries(2027, 'pays-bas').map(([d]) => d)).toEqual(['2027-01-01', '2027-03-29', '2027-04-27', '2027-05-05', '2027-05-06', '2027-05-17', '2027-12-25', '2027-12-26']);
    expect(dit(tous('08:00', '18:00', nl), midi('2027-05-05'))).toBe('Horaires à confirmer');
    expect(dit(tous('08:00', '18:00', { ...nl, x: [['2027-05-05', '08:00', '18:00']] }), midi('2027-05-05'))).toContain('Ouvert');
  });
  it('pays sans liste : aucun férié inventé, et un slug piégé ne casse rien', () => {
    for (const p of ['etats-unis', '', 'constructor', '__proto__']) expect(feries(2027, p), p).toEqual([]);
    expect(dayChoices('2027-04-01', 60, 'pays-bas').filter((d) => d.holiday).map((d) => d.day)).toEqual(['2027-04-27', '2027-05-05', '2027-05-06', '2027-05-17']);
    expect(dayChoices('2027-04-01', 60, 'japon')).toHaveLength(7);
  });
});

describe('« Comme d’hab ? » à l’heure de la ville', () => {
  const cafe = (id: string, tz?: string, over: Partial<Cafe> = {}): Cafe => ({ id, quartier: 'Centre', status: 'published', times: tous('07:00', '22:00', { tz }), ...over });
  /** Un tampon à 18 h 30, heure de New York : 23 h 30 UTC, déjà le lendemain à Bruxelles. */
  const ny = (cafeId: string, on: string): Visit => ({ cafeId, visitedOn: on, confirmation: 'confirmed', retro: null, drink: null, confirmedAt: new Date(`${on}T23:30:00Z`), timezone: NY });
  const mardis = ['2026-12-08', '2026-12-01', '2026-11-24'].map((d) => ny('a', d));
  it('trois mardis soir à New York : reconnus un mardi soir là-bas, déjà mercredi à Bruxelles', () => {
    expect(commeDhab(mardis, [cafe('a', NY), cafe('b', NY)], SOIR)).toMatchObject({ cafeId: 'a', kind: 'jour+creneau', n: 3, raison: '3 tampons un mardi à cette heure-ci en trois mois' });
    expect(commeDhab(mardis, [cafe('a', NY)], new Date('2026-12-15T14:00:00Z'))).toMatchObject({ kind: 'jour' }); // mardi 9 h là-bas : le jour, plus l'heure
    expect(commeDhab(mardis, [cafe('a', NY)], new Date('2026-12-17T14:00:00Z'))).toBeNull();
  });
  it('déjà passé aujourd’hui, au jour de la ville : rien', () => {
    expect(suggestion([...mardis, { ...ny('a', '2026-12-15'), confirmedAt: new Date('2026-12-15T13:00:00Z') }], [cafe('a', NY)], SOIR)).toBeNull();
  });
  it('un passage de Bruxelles garde son heure dans une liste d’une autre ville : ni mélange, ni suggestion', () => {
    const liege = ['2026-12-08', '2026-12-01', '2026-11-24'].map((d): Visit => ({ ...ny('l', d), timezone: undefined, confirmedAt: new Date(`${d}T17:30:00Z`) }));
    expect(commeDhab(liege, [cafe('a', NY)], SOIR)).toBeNull();
    expect(commeDhab(liege, [cafe('l')], new Date('2026-12-15T17:30:00Z'))).toMatchObject({ cafeId: 'l', kind: 'jour+creneau' });
  });
  it('la surprise tourne à minuit dans la ville, pas à Bruxelles', () => {
    const guide = [cafe('a', NY), ...['b', 'c', 'd', 'e', 'f'].map((id) => cafe(id, NY, { quartier: 'Autre' }))], at = (iso: string) => intentions(mardis, guide, new Date(iso))?.surprise?.cafeId;
    expect(at('2026-12-15T22:45:00Z')).toBeTruthy(); // minuit moins le quart à Bruxelles
    expect(at('2026-12-15T22:45:00Z')).toBe(at('2026-12-15T23:45:00Z'));
  });
  it('« Mercredi matin » et la phrase d’habitude', () => {
    expect([moment(SOIR, 'Europe/Brussels'), moment(SOIR, NY), moment(SOIR, TOKYO)]).toEqual(['Mercredi matin', 'Mardi soir', 'Mercredi matin']);
    expect(habituel('jour+creneau', SOIR, NY)).toBe('Ton café du mardi soir.');
  });
  it('« Mes petites manies » : l’heure d’un tampon est celle de la ville', () => {
    const v = (on: string, confirmedAt: string, timezone?: string): MonthVisit => ({ cafeId: 'a', cafe: 'A', quartier: null, visitedOn: on, confirmation: 'confirmed', retro: null, drink: null, confirmedAt: new Date(confirmedAt), timezone });
    expect(manies('2026-12', ['08', '09', '10'].map((d) => v(`2026-12-${d}`, `2026-12-${d}T23:30:00Z`, NY))).creneau).toEqual({ key: 'Le soir', n: 3, sur: 3 });
    expect(manies('2026-12', ['08', '09', '10'].map((d) => v(`2026-12-${d}`, `2026-12-${d}T08:00:00Z`))).creneau).toMatchObject({ key: 'Le matin' });
  });
});

describe('masquée pour aujourd’hui', () => {
  const jar = (v: string) => ({ get: (k: string) => (k === DHAB_COOKIE ? { value: v } : undefined) }) as unknown as Pick<AstroCookies, 'get'>;
  it('un instant tient jusqu’à minuit dans la ville consultée', () => {
    const c = jar('2026-12-15T14:30:00.000Z'); // 23 h 30 à Tokyo, 9 h 30 à New York, 15 h 30 à Bruxelles
    expect([masquee(c, new Date('2026-12-15T14:45:00Z'), TOKYO), masquee(c, new Date('2026-12-15T15:10:00Z'), TOKYO)]).toEqual([true, false]);
    expect([masquee(c, new Date('2026-12-16T03:00:00Z'), NY), masquee(c, new Date('2026-12-16T06:00:00Z'), NY)]).toEqual([true, false]);
    expect([masquee(c, new Date('2026-12-15T22:59:00Z')), masquee(c, new Date('2026-12-15T23:01:00Z'))]).toEqual([true, false]);
  });
  it('un jour écrit par la version d’avant garde le jour de Bruxelles ; vide ou illisible ne masque rien', () => {
    expect([masquee(jar('2026-12-15'), new Date('2026-12-15T12:00:00Z'), NY), masquee(jar('2026-12-15'), SOIR, NY)]).toEqual([true, false]);
    for (const v of ['', 'n’importe quoi']) expect(masquee(jar(v), SOIR, NY)).toBe(false);
  });
});

it('« Rebonjour ! » : le jour et l’heure affichée sont ceux de la ville', () => {
  const first = Date.parse('2026-12-15T22:00:00Z'), plus3 = first + 3 * 36e5; // 17 h puis 20 h à New York ; 23 h puis 2 h à Bruxelles
  expect([backState(first, false, plus3, NY), backState(first, false, plus3)]).toEqual(['ready', 'stale']);
  expect(backCopy('early', first, NY).text).toContain('17\u202Fh');
  expect(backState(Date.parse('2026-12-15T14:00:00Z'), false, Date.parse('2026-12-15T14:10:00Z'), TOKYO)).toBe('tomorrow'); // 23 h à Tokyo
});

describe('statut recalculé dans le navigateur', () => {
  afterEach(() => { vi.useRealTimers(); vi.unstubAllGlobals(); });
  /** Juste ce que keepOpenStatus lit : une ville, sa note de férié, son filtre « demain », des cafés. */
  function page(now: string, lieu: Record<string, string>, hours: (Times | null)[]) {
    vi.useFakeTimers({ toFake: ['Date'], now: new Date(now) });
    vi.stubGlobal('document', new EventTarget());
    vi.stubGlobal('window', { setTimeout: () => 0 });
    const span = { textContent: '' }, note = { hidden: true, querySelector: () => span }, l = { textContent: '' }, chip = { dataset: {} as Record<string, string>, querySelector: () => l };
    const items = hours.map((h) => {
      const text = { textContent: '' }, line = { dataset: {} as Record<string, string>, querySelector: () => text };
      return { dataset: { tags: 'brunch', ...(h && { hours: JSON.stringify(h) }) } as Record<string, string>, querySelector: () => line, text };
    });
    const root = Object.assign(new EventTarget(), { isConnected: true, querySelector: (s: string) => (s === '[data-filters]' ? { dataset: lieu } : s === '[data-holiday]' ? note : chip) });
    const stop = new AbortController();
    keepOpenStatus(root as never, items as never, stop.signal);
    return { items, span, note, chip, stop, relire: (iso: string) => { vi.setSystemTime(new Date(iso)); root.dispatchEvent(new Event('wc:sync')); } };
  }
  it('chaque café à l’heure de sa ville, le jour de la page aussi, et tout bouge à minuit là-bas', () => {
    const p = page('2026-12-15T23:30:00Z', { tz: NY, pays: 'etats-unis' }, [tous('08:00', '18:00', { tz: NY }), tous('08:00', '19:30', { tz: NY }), null]);
    expect(p.items.map((i) => i.text.textContent)).toEqual(['Fermé · Rouvre demain à 8\u202Fh', 'Ouvert jusqu’à 19\u202Fh\u202F30', 'Temporairement fermé']);
    expect(p.items.map((i) => i.dataset.tags)).toEqual(['brunch ouvert demain', 'brunch ouvert maintenant demain', 'brunch']);
    expect(p.chip.dataset.label).toBe('Ouvert demain (mercredi 16 décembre)');
    p.relire('2026-12-16T05:01:00Z'); // minuit passé à New York
    expect(p.items[0].text.textContent).toBe('Fermé · Rouvre à 8\u202Fh');
    expect(p.chip.dataset.label).toBe('Ouvert demain (jeudi 17 décembre)');
    p.stop.abort();
  });
  it('la réserve de férié suit le pays de la page ; sans rien, Bruxelles comme avant', () => {
    const roi = page('2027-04-27T10:00:00Z', { tz: 'Europe/Amsterdam', pays: 'pays-bas' }, []);
    expect([roi.note.hidden, roi.span.textContent]).toEqual([false, holidayNote('2027-04-27', 'pays-bas')]);
    expect(page('2027-04-27T10:00:00Z', {}, []).note.hidden).toBe(true);
    expect(page('2027-07-21T10:00:00Z', {}, []).note.hidden).toBe(false);
    expect(page('2027-07-21T10:00:00Z', { pays: 'pays-bas' }, []).note.hidden).toBe(true);
  });
});
