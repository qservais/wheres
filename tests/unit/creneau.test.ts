import { describe, expect, it } from 'vitest';
import { covers, interval, readAsk, reason, suggest, type Candidate } from '../../src/lib/creneau';
import type { Times } from '../../src/lib/open-status';

// Issue 150 : un créneau entier, de 14 h à 15 h, face à chaque cas qui trompe. Jeudi 31/12/2026 est un jour ordinaire, vendredi 1/1/2027 un férié.
const JEU = '2026-12-31', FERIE = '2027-01-01';
const every = (...s: [string, string][]): Times => ({ h: [0, 1, 2, 3, 4, 5, 6].flatMap((d) => s.map(([o, c]) => [d, o, c] as Times['h'][number])), x: [] });
const say = (t: Times | null, day = JEU, start = 14 * 60, dur = 60) => { const c = covers(t, day, start, dur); return c.ok === 'yes' ? `yes ${c.from}-${c.to}` : c.ok; };

describe('couvrir tout le créneau', () => {
  it('fermeture à 14 h 30, pause, plages contiguës, fin à 15 h pile', () => {
    expect(say(every(['10:00', '17:00']))).toBe('yes 600-1020');
    expect(say(every(['09:00', '14:30']))).toBe('no');
    expect(say(every(['09:00', '14:00'], ['14:30', '18:00']))).toBe('no'); // pause au milieu
    expect(say(every(['09:00', '14:30'], ['14:30', '18:00']))).toBe('yes 540-1080'); // il ne ferme pas entre les deux
    expect(say(every(['07:00', '15:00']))).toBe('yes 420-900');
    expect(say(every(['14:00', '15:00']))).toBe('yes 840-900');
    expect(say(every(['14:30', '18:00']))).toBe('no'); // ouvre après le début
    expect(say(null)).toBe('no'); // fermé pour un temps
  });
  it('férié sans annonce : ni oui ni non ; annoncé par le café : ses heures', () => {
    expect(say(every(['10:00', '17:00']), FERIE)).toBe('unsure');
    const annonce: Times = { ...every(['10:00', '17:00']), x: [[FERIE, '11:00', '16:00']] };
    expect(say(annonce, FERIE)).toBe('yes 660-960');
    expect(say({ ...annonce, x: [[FERIE, '', '']] }, FERIE)).toBe('no');
    expect(say({ ...annonce, x: [[FERIE, null, null]] }, FERIE)).toBe('unsure');
    expect(say({ h: [], x: [] })).toBe('unsure'); // horaires absents
  });
  it('minuit : le créneau traverse, ou tombe dans le service de la veille', () => {
    const bar = every(['18:00', '01:00']);
    expect(say(bar, '2026-12-29', 23 * 60 + 30, 60)).toBe('yes 1080-1500');
    expect(say(bar, '2026-12-29', 30, 30)).toBe('yes -360-60'); // 0 h 30 : encore le service de la veille
    expect(say(bar, '2026-12-29', 30, 60)).toBe('no'); // il ferme à 1 h
    expect(say(every(['18:00', '23:45']), '2026-12-29', 23 * 60 + 30, 60)).toBe('no');
    // Le créneau déborde sur un férié non confirmé, ou suit la nuit d'un férié : on ne sait pas.
    expect(say(every(['18:00', '00:00']), JEU, 23 * 60 + 30, 60)).toBe('unsure'); // ouvert jusqu'à minuit, la suite dépend du férié
    expect(say(every(['07:00', '15:00']), JEU, 23 * 60 + 30, 60)).toBe('no'); // fermé bien avant minuit : le férié du lendemain n'y change rien
    expect(say(every(['18:00', '00:00'], ['00:00', '02:00']), '2026-12-29', 23 * 60 + 30, 60)).toBe('yes 1080-1560'); // la plage continue d'un jour à l'autre
    expect(say(bar, '2027-01-02', 30, 30)).toBe('unsure');
    expect(say(bar, '2027-01-02', 19 * 60, 60)).toBe('yes 1080-1500'); // le soir même, la veille ne compte plus
  });
});

describe('suggestions', () => {
  const cafe = (name: string, times: Times | null, service: Candidate['service'] = 'place') => ({ name, times, service });
  const ok = every(['10:00', '17:00']), ask = { day: JEU, start: 14 * 60, dur: 60 };
  const names = (r: ReturnType<typeof suggest<ReturnType<typeof cafe>>>) => [r.picks, r.more, r.unknown].map((l) => l.map((x) => x.item.name).join(','));
  it('zéro, une, plus de trois : jamais plus de trois d’abord, une seule quand il n’y en a qu’une', () => {
    expect(names(suggest([cafe('a', every(['09:00', '14:30']))], ask))).toEqual(['', '', '']);
    expect(names(suggest([cafe('a', ok), cafe('b', every(['09:00', '14:30']))], ask))).toEqual(['a', '', '']);
    expect(names(suggest(['a', 'b', 'c', 'd', 'e'].map((n) => cafe(n, ok)), ask))).toEqual(['a,b,c', 'd,e', '']);
  });
  it('deux adresses d’une même maison : chacune est jugée seule', () => {
    expect(names(suggest([cafe('Mug (Carmes)', ok), cafe('Mug (Guillemins)', every(['10:00', '14:00']))], ask))).toEqual(['Mug (Carmes)', '', '']);
  });
  it('assis : ni boutique seule ni comptoir à emporter, les inconnues à part', () => {
    const list = [cafe('place', ok), cafe('emporter', ok, 'emporter'), cafe('boutique', ok, 'boutique'), cafe('inconnu', ok, null), cafe('ferie', { h: [], x: [] })];
    expect(names(suggest(list, { ...ask, mode: 'assis' }))).toEqual(['place', '', 'inconnu,ferie']);
    expect(suggest(list, { ...ask, mode: 'assis' }).unknown.map((u) => u.why)).toEqual(['service', 'horaires']);
    expect(names(suggest(list, { ...ask, mode: 'emporter' }))).toEqual(['place,emporter', '', 'inconnu,ferie']);
    expect(names(suggest(list, ask))).toEqual(['place,emporter,boutique', 'inconnu', 'ferie']); // peu importe : tout ce qui est ouvert, étiqueté
  });
});

describe('textes et paramètres', () => {
  const plain = (s: string) => s.replace(/\s/g, ' ');
  it('intervalle complet et raison concrète', () => {
    expect(plain(interval(14 * 60, 60))).toBe('de 14 h à 15 h');
    expect(plain(interval(23 * 60 + 30, 60))).toBe('de 23 h 30 à 0 h 30');
    expect(plain(reason({ from: 600, to: 1020 }))).toBe('Ouvert de 10 h à 17 h · Pour toute ta pause');
    expect(plain(reason({ from: -360, to: 60 }))).toBe('Ouvert de 18 h à 1 h · Pour toute ta pause'); // service commencé la veille
  });
  it('un créneau incomplet ou inventé ne donne rien', () => {
    const read = (q: string) => readAsk(new URLSearchParams(q), [JEU]);
    expect(read(`jour=${JEU}&debut=14:00&duree=60&mode=assis`)).toEqual({ day: JEU, start: 840, dur: 60, mode: 'assis' });
    expect(read(`jour=${JEU}&debut=14:00&duree=60&mode=x`)?.mode).toBe('');
    for (const q of [`jour=${JEU}&debut=14:00`, `jour=2031-01-01&debut=14:00&duree=60`, `jour=${JEU}&debut=14:10&duree=60`, `jour=${JEU}&debut=25:00&duree=60`, `jour=${JEU}&debut=14:00&duree=45`]) expect(read(q)).toBeNull();
  });
});
