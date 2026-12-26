import { describe, expect, it } from 'vitest';
import { groupStatus, holidayNote, opensOn, statusAt, type Times } from '../../src/lib/open-status';

const at = (d: string, h: string) => new Date(`${d}T${h}:00+01:00`); // décembre : heure d'hiver
const text = (t: Times, d: string, h: string) => { const s = statusAt(t, at(d, h)); return `${s.state} | ${s.text.replace(/\s/g, ' ')}`; };
const days = [0, 1, 2, 3, 4, 5];
const split: Times = { h: days.flatMap((d) => [[d, '10:00', '15:00'], [d, '16:00', '19:00']] as Times['h']), x: [] };
const TUE = '2026-12-22', XMAS = '2026-12-25';

describe('statut d’ouverture', () => {
  it('pause de l’après-midi, fermeture proche, soir', () => {
    expect(text(split, TUE, '09:00')).toBe('closed | Fermé · Rouvre à 10 h');
    expect(text(split, TUE, '14:29')).toBe('open | Ouvert jusqu’à 15 h');
    expect(text(split, TUE, '15:40')).toBe('closed | Fermé · Rouvre à 16 h');
    expect(text(split, TUE, '16:00')).toBe('open | Ouvert jusqu’à 19 h');
    expect(text(split, TUE, '18:29')).toBe('open | Ouvert jusqu’à 19 h');
    expect(text(split, TUE, '18:30')).toBe('soon | Ferme dans 30 min');
    expect(text(split, TUE, '19:00')).toBe('closed | Fermé · Rouvre demain à 10 h');
  });
  it('samedi soir : lundi, le dimanche étant fermé', () => {
    expect(text(split, '2026-12-19', '20:00')).toBe('closed | Fermé · Rouvre lundi');
  });
  it('férié : à confirmer sans exception, sûr avec', () => {
    expect(text(split, XMAS, '11:00')).toBe('unsure | Horaires à confirmer');
    expect(text({ ...split, x: [[XMAS, '', '']] }, XMAS, '11:00')).toBe('closed | Fermé · Rouvre demain à 10 h');
    expect(text({ ...split, x: [[XMAS, '09:00', '12:30']] }, XMAS, '11:00')).toBe('open | Ouvert jusqu’à 12 h 30');
    expect(text(split, '2026-12-24', '20:00')).toBe('closed | Fermé'); // on ne promet pas une réouverture le 25
    expect(text({ h: [[1, '10:00', '18:00']], x: [] }, XMAS, '11:00')).toBe('closed | Fermé · Rouvre mardi'); // fermé le vendredi de toute façon
  });
  it('horaires absents ou exception sans heures : à confirmer', () => {
    expect(text({ h: [], x: [] }, TUE, '11:00')).toBe('unsure | Horaires à confirmer');
    expect(text({ ...split, x: [[TUE, null, null]] }, TUE, '11:00')).toBe('unsure | Horaires à confirmer');
  });
  it('après minuit, le créneau de la veille compte encore', () => {
    const bar: Times = { h: [[0, '18:00', '02:00']], x: [] };
    expect(text(bar, TUE, '01:00')).toBe('open | Ouvert jusqu’à 2 h');
    expect(text({ h: [[1, '18:00', '00:00']], x: [] }, TUE, '20:00')).toBe('open | Ouvert jusqu’à minuit');
    expect(text(bar, TUE, '01:45')).toBe('soon | Ferme dans 15 min');
    expect(text(bar, TUE, '02:00')).toBe('closed | Fermé · Rouvre lundi');
  });
  it('« Ouvert aujourd’hui » ne compte que les ouvertures établies', () => {
    expect(opensOn(split, TUE)).toBe(true);
    expect(opensOn(split, XMAS)).toBe(false); // horaire habituel seul un jour férié
    expect(opensOn({ ...split, x: [[XMAS, null, null]] }, XMAS)).toBe(false); // annonce sans heures
    expect(opensOn({ ...split, x: [[XMAS, '09:00', null]] }, XMAS)).toBe(false); // annonce incomplète
    expect(opensOn({ ...split, x: [[XMAS, '09:00', '12:30']] }, XMAS)).toBe(true);
    expect(opensOn({ ...split, x: [[XMAS, '', '']] }, XMAS)).toBe(false);
    expect(opensOn({ ...split, x: [[XMAS, '09:00', '12:30'], [XMAS, '', '']] }, XMAS)).toBe(false); // la fermeture explicite prime
    expect(opensOn({ h: [], x: [] }, TUE)).toBe(false);
    expect(opensOn(split, '2026-12-20')).toBe(false); // dimanche, fermé
    expect(opensOn(split, '2026-12-26')).toBe(true); // retour à un jour ordinaire
    // Le filtre du jour et le statut de l'instant lisent les mêmes créneaux : jamais « ouvert » d'un côté et « à confirmer » de l'autre.
    for (const t of [split, { ...split, x: [[XMAS, null, null]] } as Times, { ...split, x: [[XMAS, '09:00', '12:30']] } as Times]) expect(opensOn(t, XMAS)).toBe(statusAt(t, at(XMAS, '11:00')).state !== 'unsure');
    // Une plage terminée : il a ouvert ce jour, il n'est plus « Ouvert maintenant ».
    expect(opensOn(split, TUE)).toBe(true);
    expect(text(split, TUE, '19:30')).toBe('closed | Fermé · Rouvre demain à 10 h');
  });
  it('nuit après un férié non confirmé : on ne sait pas', () => {
    const bar: Times = { h: [[4, '18:00', '02:00'], [5, '18:00', '02:00']], x: [] };
    expect(text(bar, '2026-12-26', '00:30')).toBe('unsure | Horaires à confirmer');
    expect(text(bar, '2026-12-26', '03:00')).toBe('closed | Fermé · Rouvre à 18 h');
  });
  it('note du jour férié', () => {
    expect(holidayNote(XMAS)).toMatch(/^Noël : /);
    expect(holidayNote('2027-03-29')).toMatch(/^Lundi de Pâques : /);
    expect(holidayNote('2026-12-24')).toBe('');
  });
  it('plusieurs adresses', () => {
    const o = { state: 'open', text: 'o' } as const, c = { state: 'closed', text: 'c' } as const, u = { state: 'unsure', text: 'u' } as const;
    expect(groupStatus([o, c]).text).toBe('1 adresse ouverte sur 2');
    expect(groupStatus([o, { ...o, text: 'o2' }]).text).toBe('2 adresses ouvertes');
    expect(groupStatus([c, u]).state).toBe('unsure');
    const soon = (n: number) => ({ state: 'soon', text: `Ferme dans ${n} min` }) as const;
    expect(groupStatus([soon(10), soon(10)]).text).toBe('Ferme dans 10 min');
    expect(groupStatus([soon(10), soon(20)])).toEqual({ state: 'soon', text: 'Bientôt fermé' });
    expect(groupStatus([statusAt({ h: [[1, '18:00', '20:00']], x: [] }, at(TUE, '15:40')), statusAt(split, at(TUE, '15:40'))]).text).toMatch(/Rouvre à 16/);
  });
});
