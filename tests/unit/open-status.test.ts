import { describe, expect, it } from 'vitest';
import { groupStatus, opensOn, statusAt, type Times } from '../../src/lib/open-status';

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
  it('« Ouvert aujourd’hui » garde son sens un jour férié', () => {
    expect(opensOn(split, XMAS)).toBe(true);
    expect(opensOn({ ...split, x: [[XMAS, '', '']] }, XMAS)).toBe(false);
  });
  it('plusieurs adresses', () => {
    const o = { state: 'open', text: '' } as const, c = { state: 'closed', text: '' } as const, u = { state: 'unsure', text: '' } as const;
    expect(groupStatus([o, c]).text).toBe('1 adresse ouverte sur 2');
    expect(groupStatus([o, o]).text).toBe('2 adresses ouvertes');
    expect(groupStatus([c, u]).state).toBe('unsure');
    expect(groupStatus([c, c]).text).toBe('Fermé');
  });
});
