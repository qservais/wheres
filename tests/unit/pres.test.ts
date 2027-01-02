import { describe, expect, it } from 'vitest';
import type { AstroCookies } from 'astro';
import { maniesOff, presOff, setManies, setPres } from '../../src/lib/comme-dhab';
import type { Times } from '../../src/lib/open-status';
import { meters, PRES_RADIUS_M, presPick, proche, type Pres } from '../../src/lib/pres';

// « À deux pas », phase 6 (issue 194). Données fictives. Mardi 15/12/2026, 11 h à Bruxelles. Vendredi 25/12/2026 est férié.
const NOW = new Date('2026-12-15T10:00:00Z');
const ICI = { lat: 50.6400, lon: 5.5700 };
const every = (o = '08:00', c = '18:00'): Times => ({ h: [0, 1, 2, 3, 4, 5, 6].map((d) => [d, o, c]), x: [] });
/** Un café à `m` mètres au nord. */
const a = (name: string, m: number, over: Partial<Pres> = {}): Pres => ({ name, href: `/fr/be/liege/${name}/`, lat: ICI.lat + m / 111_195, lon: ICI.lon, hours: every(), bon: false, ends: null, ...over });

describe('à deux pas', () => {
  it('rien sans adresse, ni hors du rayon', () => {
    expect(presPick([], ICI, NOW)).toBeNull();
    expect(presPick([a('loin', PRES_RADIUS_M + 20)], ICI, NOW)).toBeNull();
    expect(presPick([a('pres', PRES_RADIUS_M - 20)], ICI, NOW)?.p.name).toBe('pres');
  });
  it('la plus proche, mais un bon passe avant une adresse à visiter', () => {
    expect(presPick([a('b', 200), a('a', 100)], ICI, NOW)?.p.name).toBe('a');
    const hit = presPick([a('a', 100), a('bon', 250, { bon: true })], ICI, NOW)!;
    expect(hit.p.name).toBe('bon');
    expect(Math.round(hit.m / 10) * 10).toBe(250);
  });
  it('à la porte : « tout près », jamais « 0 m »', () => { expect([0, 19, 20, 120].map(proche)).toEqual(['tout près', 'tout près', '20\u00A0m', '120\u00A0m']); });
  it('un bon qui finit laisse l’adresse gardée, sous son autre motif ; sans elle, plus rien', () => {
    const fin = +NOW + 60_000, bon = a('bon', 100, { bon: true, ends: fin, garde: true });
    expect(presPick([bon], ICI, NOW)?.p).toMatchObject({ name: 'bon', bon: true });
    expect(presPick([bon], ICI, new Date(fin))?.p).toMatchObject({ name: 'bon', bon: false, ends: null });
    expect(presPick([{ ...bon, garde: false }], ICI, new Date(fin))).toBeNull();
  });
  it('ouvert pour sûr seulement : fermé, ferme dans la demi-heure, horaires inconnus, férié sans annonce', () => {
    expect(presPick([a('ferme', 50, { hours: every('14:00', '18:00') })], ICI, NOW)).toBeNull();
    expect(presPick([a('bientot', 50, { hours: every('08:00', '11:20') })], ICI, NOW)).toBeNull();
    expect(presPick([a('inconnu', 50, { hours: null })], ICI, NOW)).toBeNull();
    expect(presPick([a('ferie', 50)], ICI, new Date('2026-12-25T10:00:00Z'))).toBeNull();
  });
  it('bon expiré : il ne compte plus, l’adresse à visiter derrière lui reste', () => {
    const list = [a('bon', 50, { bon: true, ends: +NOW - 1 }), a('a', 200)];
    expect(presPick(list, ICI, NOW)?.p.name).toBe('a');
    expect(presPick([a('bon', 50, { bon: true, ends: +NOW + 60_000 })], ICI, NOW)?.p.name).toBe('bon');
  });
  it('distance lisible', () => {
    expect([meters(124), meters(996), meters(1240)]).toEqual(['120\u00A0m', '1000\u00A0m', '1,2\u00A0km']);
  });
});

describe('réglage', () => {
  const URL_ = new URL('https://wheres.coffee/fr/profil/parametres/');
  const all = new Map<string, string>();
  const cookies = { get: (k: string) => (all.has(k) ? { value: all.get(k)! } : undefined), set: (k: string, v: string) => void all.set(k, v) } as unknown as AstroCookies;
  it('allumé par défaut, coupé pour ce membre seulement, sans toucher aux autres réglages', () => {
    expect(presOff(cookies, 'u1')).toBe(false);
    setPres(cookies, URL_, 'u1', false);
    expect(presOff(cookies, 'u1')).toBe(true);
    expect(presOff(cookies, 'u2')).toBe(false); // changement de compte
    expect(maniesOff(cookies, 'u1')).toBe(false);
    setManies(cookies, URL_, 'u1', false);
    setPres(cookies, URL_, 'u1', true);
    expect([presOff(cookies, 'u1'), maniesOff(cookies, 'u1')]).toEqual([false, true]);
  });
});
