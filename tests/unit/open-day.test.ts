import { describe, expect, it } from 'vitest';
import { dayChoices, dayLine, todayNotice, type Times } from '../../src/lib/open-status';

// La page « ouverts aujourd'hui » : un café, un jour entier, avec la règle de la fiche et d'Explorer.
const at = (d: string, h: string) => new Date(`${d}T${h}:00+01:00`); // décembre : heure d'hiver
const split: Times = { h: [0, 1, 2, 3, 4, 5].flatMap((d) => [[d, '10:00', '15:00'], [d, '16:00', '19:00']] as Times['h']), x: [] };
const TUE = '2026-12-22', XMAS = '2026-12-25', USUAL = '10:00-15:00 16:00-19:00';
const line = (t: Times | null, d: string, h?: string) => {
  const l = dayLine(t, d, h ? at(d, h) : undefined);
  return `${l.group} | ${l.text.replace(/\s/g, ' ')} | ${l.slots.map((s) => `${s.opens}-${s.closes}`).join(' ')}`;
};

describe('un jour entier', () => {
  it('aujourd’hui : avant l’ouverture, ouvert, pause, soir, jour de fermeture', () => {
    expect(line(split, TUE, '09:00')).toBe(`later | Ouvre à 10 h | ${USUAL}`);
    expect(line(split, TUE, '11:00')).toBe(`now | Ouvert jusqu’à 15 h | ${USUAL}`);
    expect(line(split, TUE, '15:30')).toBe(`later | Ouvre à 16 h | ${USUAL}`);
    expect(line(split, TUE, '19:30')).toBe(`closed | Fermé pour aujourd’hui | ${USUAL}`);
    expect(line(split, '2026-12-20', '11:00')).toBe('closed | Fermé aujourd’hui | '); // dimanche
  });
  it('minuit : le créneau de la veille compte encore, celui du jour va au-delà de minuit', () => {
    const bar: Times = { h: [[0, '18:00', '02:00']], x: [] };
    expect(line(bar, TUE, '01:00')).toBe('now | Ouvert jusqu’à 2 h | '); // mardi 1 h : encore le lundi soir
    expect(line(bar, '2026-12-21')).toBe('open |  | 18:00-02:00');
    // Nuit qui suit un férié non confirmé : le créneau de la veille est incertain, ceux du jour restent annoncés.
    const tard: Times = { h: [0, 1, 2, 3, 4, 5, 6].flatMap((d) => [[d, '10:00', '15:00'], [d, '18:00', '02:00']] as Times['h']), x: [] };
    expect(line(tard, '2026-12-26', '01:00')).toBe('later | Ouvre à 10 h | 10:00-15:00 18:00-02:00');
  });
  it('fête : à confirmer sans annonce, veille et lendemain aux horaires habituels', () => {
    expect(line(split, XMAS, '11:00')).toBe('unsure | Horaires à confirmer | ');
    expect(line(split, XMAS)).toBe('unsure | Horaires à confirmer | ');
    expect(line(split, '2026-12-24')).toBe(`open |  | ${USUAL}`);
    expect(line(split, '2026-12-26')).toBe(`open |  | ${USUAL}`);
    expect(dayLine({ ...split, x: [[XMAS, '09:00', '12:30']] }, XMAS)).toEqual({ group: 'open', text: '', slots: [{ opens: '09:00', closes: '12:30' }], announced: true });
    expect(line({ ...split, x: [[XMAS, '', '']] }, XMAS)).toBe('closed | Fermé | ');
    expect(line({ ...split, x: [[XMAS, null, null]] }, XMAS)).toBe('unsure | Horaires à confirmer | ');
  });
  it('aucun horaire : à confirmer, jamais fermé ; fermé pour un temps : dit tel quel', () => {
    expect(line({ h: [], x: [] }, TUE, '11:00')).toBe('unsure | Horaires à confirmer | ');
    expect(line(null, TUE, '11:00')).toBe('closed | Temporairement fermé | ');
  });
  it('deux adresses d’une même marque : chacune son statut', () => {
    const autre: Times = { h: [[1, '08:00', '12:00']], x: [] };
    expect([split, autre].map((t) => dayLine(t, TUE, at(TUE, '13:00')).group)).toEqual(['now', 'closed']);
  });
});

describe('jours proposés', () => {
  it('la semaine, puis les fériés à venir, jamais un jour passé', () => {
    const c = dayChoices(XMAS);
    expect(c.map((x) => x.day)).toEqual(['2026-12-25', '2026-12-26', '2026-12-27', '2026-12-28', '2026-12-29', '2026-12-30', '2026-12-31', '2027-01-01']);
    expect(c[0].holiday).toBe('Noël');
    expect(c.at(-1)!.holiday).toBe('Nouvel An');
    expect(dayChoices('2026-12-26').map((x) => x.day)).not.toContain(XMAS);
    expect(dayChoices('2027-03-01').map((x) => x.day).at(-1)).toBe('2027-03-29'); // lundi de Pâques, dans les 60 jours
  });
});

// Fiche café : l'exception du jour, avant « Y aller ».
describe('exception du jour sur la fiche', () => {
  const say = (t: Times, d: string, h = '11:00') => { const n = todayNotice(t, at(d, h)); return n && `${n.kind} | ${n.text} | ${n.detail.replace(/\s/g, ' ')}`; };
  it('jour normal et lendemain d’une fête : rien', () => {
    expect(say(split, TUE)).toBeNull();
    expect(say({ ...split, x: [[XMAS, '', '']] }, '2026-12-24')).toBeNull();
    expect(say({ ...split, x: [[XMAS, '', '']] }, '2026-12-26')).toBeNull();
    expect(say(split, '2026-12-20')).toBeNull(); // dimanche, fermé chaque semaine : pas une exception
    expect(say({ h: [], x: [] }, TUE)).toBeNull(); // aucun horaire : rien d'inhabituel ce jour-là
  });
  it('fermeture de Noël : la reprise est donnée quand elle est connue', () => {
    expect(say({ ...split, x: [[XMAS, '', '']] }, XMAS)).toBe('closed | Fermé aujourd’hui | vendredi 25 décembre · Rouvre demain à 10 h');
    // Bar ouvert jusqu'à 2 h la veille : pas de « fermé » à 0 h 30, puis la ligne revient.
    const bar: Times = { h: [0, 1, 2, 3, 4, 5, 6].map((d) => [d, '18:00', '02:00']), x: [[TUE, '', '']] };
    expect(say(bar, TUE, '00:30')).toBeNull();
    expect(say(bar, TUE, '03:00')).toBe('closed | Fermé aujourd’hui | mardi 22 décembre · Rouvre demain à 18 h');
    // Le 1er janvier suit sans annonce : on ne devine pas au-delà d'un jour incertain.
    expect(say({ ...split, x: [['2026-12-31', '', '']] }, '2026-12-31')).toBe('closed | Fermé aujourd’hui | jeudi 31 décembre');
  });
  it('ouverture exceptionnelle à deux créneaux, férié incertain, annonce sans heures', () => {
    expect(say({ ...split, x: [[XMAS, '09:00', '12:30'], [XMAS, '14:00', '17:00']] }, XMAS)).toBe('special | Horaires particuliers aujourd’hui | vendredi 25 décembre · 09 h 00–12 h 30, 14 h 00–17 h 00');
    expect(say(split, XMAS)).toBe('unsure | Horaires à confirmer aujourd’hui | vendredi 25 décembre');
    expect(say({ ...split, x: [[TUE, null, null]] }, TUE)).toBe('unsure | Horaires à confirmer aujourd’hui | mardi 22 décembre');
    // Férié un jour de fermeture hebdomadaire : rien d'inhabituel.
    expect(say({ h: [[0, '10:00', '15:00']], x: [] }, XMAS)).toBeNull();
  });
});
