import { describe, expect, it } from 'vitest';
import { groupStatus, holidayNote, lateText, nextOpening, opensOn, statusAt, tomorrowSearch, type Times } from '../../src/lib/open-status';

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

describe('Explorer sans café ouvert maintenant : prochaine ouverture établie (issue 146)', () => {
  const late: Times = { h: days.map((d) => [d, '12:00', '18:00']), x: [] };
  const say = (list: Times[], d: string, h: string) => {
    const r = nextOpening(list.map((times, item) => ({ item, times })), at(d, h)), t = lateText(r);
    return { cafe: r.first?.item, text: `${t.lead}${r.first ? '[café]' : ''}${t.when}`.replace(/\s/g, ' '), tomorrow: t.tomorrow.replace(/\s/g, ' ') };
  };
  it('pendant une pause : la réouverture la plus proche, pas la première de la liste', () => {
    expect(say([late, split], TUE, '15:40')).toEqual({ cafe: 1, text: 'Prochaine ouverture connue : [café], rouvre à 16 h.', tomorrow: 'Voir demain, mercredi 23 décembre' });
    expect(say([late, split], TUE, '09:00').cafe).toBe(1);
  });
  it('après la dernière fermeture : demain, avec sa date', () => {
    expect(say([late, split], TUE, '19:30')).toEqual({ cafe: 1, text: 'Prochaine ouverture connue : [café], rouvre demain à 10 h.', tomorrow: 'Voir demain, mercredi 23 décembre' });
  });
  it('après minuit, « demain » est le jour suivant', () => {
    expect(say([split], '2026-12-23', '00:10').tomorrow).toBe('Voir demain, jeudi 24 décembre');
  });
  it('veille de férié : rien de promis pour le 25, et pas de « Voir demain » sans ouverture établie', () => {
    expect(say([split], '2026-12-24', '20:00')).toEqual({ cafe: undefined, text: 'On ne connaît pas encore la prochaine ouverture. Horaires à confirmer pour 1 café.', tomorrow: '' });
    // Un café a annoncé sa fermeture le 25 : il rouvre samedi, mais les deux autres ouvriront peut-être demain et on le dit.
    expect(say([split, split, { ...split, x: [[XMAS, '', '']] }], '2026-12-24', '20:00')).toEqual({ cafe: 2, text: 'Prochaine ouverture connue : [café], rouvre samedi. Horaires à confirmer pour 2 autres cafés.', tomorrow: '' });
    // Un café a annoncé son 25 : lui seul compte pour demain.
    expect(say([split, { ...split, x: [[XMAS, '09:00', '12:30']] }], '2026-12-24', '20:00')).toEqual({ cafe: 1, text: 'Prochaine ouverture connue : [café], rouvre demain à 9 h. Horaires à confirmer pour 1 autre café.', tomorrow: 'Voir demain, vendredi 25 décembre' });
  });
  it('jour entièrement incertain : on le dit, sans heure ni « tout est fermé »', () => {
    expect(say([split, late], XMAS, '11:00')).toEqual({ cafe: undefined, text: 'On ne connaît pas encore la prochaine ouverture. Horaires à confirmer pour 2 cafés.', tomorrow: 'Voir demain, samedi 26 décembre' });
  });
  it('une adresse incertaine ne passe jamais pour la plus proche', () => {
    const sure: Times = { ...late, x: [[XMAS, '14:00', '18:00']] };
    expect(say([split, sure], XMAS, '11:00')).toEqual({ cafe: 1, text: 'Prochaine ouverture connue : [café], rouvre à 14 h. Horaires à confirmer pour 1 autre café.', tomorrow: 'Voir demain, samedi 26 décembre' });
  });
  it('un café fermé pour un temps ne compte pas', () => {
    expect(nextOpening([{ item: 0, times: null }], at(TUE, '19:30'))).toMatchObject({ first: undefined, unsure: 0, demain: 0 });
  });
  it('« Voir demain » garde le mot, les envies et le tri ; « maintenant » et « ouvert aujourd’hui » tombent', () => {
    expect(tomorrowSearch('?q=carr%C3%A9&tag=matcha&tag=maintenant&tag=ouvert&nonvisites=1&tri=likes')).toBe('?q=carr%C3%A9&nonvisites=1&tri=likes&tag=matcha&tag=demain');
    expect(tomorrowSearch('?tag=maintenant&tag=demain')).toBe('?tag=demain');
  });
});
