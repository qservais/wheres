import { describe, expect, it } from 'vitest';
import type { AstroCookies } from 'astro';
import { DHAB_PREFS, IGNORED_MAX, maniesOff, QUIET_DAYS, quiet, readState, seen, setManies, touched, writeState, type DhabState } from '../../src/lib/comme-dhab';
import { plus } from '../../src/lib/open-status';

// « Comme d’hab ? », phase 4 (issue 192) : le réglage de l'appareil et l'espacement, sur des données fictives.
const VIDE: DhabState = { off: false, since: '', streak: 0, last: '', until: '' };
const URL_ = new URL('https://wheres.coffee/fr/explore/');
function jar() {
  const all = new Map<string, string>();
  return { all, cookies: { get: (k: string) => (all.has(k) ? { value: all.get(k)! } : undefined), set: (k: string, v: string) => void all.set(k, v) } as unknown as AstroCookies };
}
/** Une suite de jours : `true` si la suggestion est montrée ce jour-là (et alors vue, sans geste). */
function semaine(from: string, days: number, s = VIDE) {
  const shown: boolean[] = [];
  for (let i = 0; i < days; i++) {
    const today = plus(from, i), show = !quiet(s, today);
    shown.push(show);
    if (show) s = seen(s, today);
  }
  return { shown, s };
}

describe('espacement', () => {
  it('ignorée trois jours : silence les sept suivants, puis elle revient', () => {
    const { shown } = semaine('2026-12-21', 12);
    expect(shown).toEqual([true, true, true, false, false, false, false, false, false, false, true, true]);
    expect([IGNORED_MAX, QUIET_DAYS]).toEqual([3, 7]);
  });
  it('le troisième jour, elle reste à l’écran jusqu’au soir', () => {
    const { s } = semaine('2026-12-21', 3);
    expect(quiet(s, '2026-12-23')).toBe(false);
    expect(quiet(s, '2026-12-24')).toBe(true);
  });
  it('un même jour ne compte qu’une fois, même rouverte dix fois', () => {
    let s = VIDE;
    for (let i = 0; i < 10; i++) s = seen(s, '2026-12-21');
    expect(s.streak).toBe(1);
  });
  it('un geste remet le compte à zéro et lève le silence prévu', () => {
    const { s } = semaine('2026-12-21', 3);
    expect(quiet(touched(s), '2026-12-24')).toBe(false);
    expect(semaine('2026-12-22', 2, touched(seen(VIDE, '2026-12-21'))).s.until).toBe('');
  });
  it('un geste arrivé avant le signal « vue » du jour : ce jour n’est pas compté comme ignoré', () => {
    const s = seen(touched(semaine('2026-12-21', 2).s, '2026-12-23'), '2026-12-23');
    expect([s.streak, s.until]).toEqual([0, '']);
  });
  it('des jours vus sans se suivre comptent aussi', () => {
    let s = VIDE;
    for (const d of ['2026-12-01', '2026-12-08', '2026-12-15']) s = seen(s, d);
    expect(s.until).toBe('2026-12-22');
  });
});

describe('cookie de l’appareil', () => {
  it('aller-retour, puis réouverture : le réglage est gardé un an, illisible par les scripts', () => {
    const { all, cookies } = jar(), opts: unknown[] = [];
    (cookies as unknown as { set: (k: string, v: string, o: unknown) => void }).set = (k, v, o) => { all.set(k, v); opts.push(o); };
    const s = { off: true, since: '2026-12-27', streak: 2, last: '2026-12-26', until: '' };
    writeState(cookies, URL_, 'membre-a', s);
    expect(readState(cookies, 'membre-a')).toEqual(s);
    expect(opts[0]).toMatchObject({ httpOnly: true, secure: true, sameSite: 'lax', maxAge: 365 * 86_400, path: '/' });
  });
  it('changement de compte : le réglage du précédent ne s’applique pas', () => {
    const { cookies } = jar();
    writeState(cookies, URL_, 'membre-a', { ...VIDE, off: true, since: '2026-12-27', until: '2027-01-03' });
    expect(readState(cookies, 'membre-b')).toEqual(VIDE);
  });
  it('« Mes petites manies » (issue 193) : un réglage à part, qui ne vaut que pour son compte', () => {
    const { cookies } = jar();
    expect(maniesOff(cookies, 'membre-a')).toBe(false);
    setManies(cookies, URL_, 'membre-a', false);
    expect([maniesOff(cookies, 'membre-a'), maniesOff(cookies, 'membre-b'), readState(cookies, 'membre-a').off]).toEqual([true, false, false]);
    setManies(cookies, URL_, 'membre-a', true);
    expect(maniesOff(cookies, 'membre-a')).toBe(false);
  });
  it('cookie absent ou abîmé : réglage par défaut, jamais d’erreur', () => {
    const { all, cookies } = jar();
    expect(readState(cookies, 'membre-a')).toEqual(VIDE);
    all.set(DHAB_PREFS, 'membre-a|1|pas-une-date|-4|2026-13-99x|zzz');
    expect(readState(cookies, 'membre-a')).toEqual({ ...VIDE, off: true });
    all.set(DHAB_PREFS, 'membre-a|0|2026-99-99|999|2026-12-21|');
    expect(readState(cookies, 'membre-a').since).toBe('');
    expect(readState(cookies, 'membre-a').streak).toBe(IGNORED_MAX);
  });
});
