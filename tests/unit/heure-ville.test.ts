import { expect, it } from 'vitest';
import { enClair, heureLocale, instantDe } from '../../src/lib/heure-ville';

it('l’heure locale devient un instant, et revient', () => {
  const x = instantDe('2027-01-02T08:00');
  expect(x).toEqual({ kind: 'ok', at: new Date('2027-01-02T07:00:00Z') });
  expect(heureLocale(new Date('2027-01-02T07:00:00Z'))).toBe('2027-01-02T08:00');
  expect(instantDe('2027-07-02T08:00')).toEqual({ kind: 'ok', at: new Date('2027-07-02T06:00:00Z') });
  expect(instantDe('2027-01-02T08:00', 'Europe/London')).toEqual({ kind: 'ok', at: new Date('2027-01-02T08:00:00Z') });
});
it('changement d’heure : une heure sautée est refusée, une heure double demande un choix', () => {
  expect(instantDe('2027-03-28T02:30')).toEqual({ kind: 'absente' });
  expect(instantDe('2027-10-31T02:30')).toEqual({ kind: 'double', first: new Date('2027-10-31T00:30:00Z'), second: new Date('2027-10-31T01:30:00Z') });
  expect(instantDe('2027-03-28T03:00')).toEqual({ kind: 'ok', at: new Date('2027-03-28T01:00:00Z') });
  expect(instantDe('2027-10-31T01:59').kind).toBe('ok');
});
it('une date impossible est illisible', () => {
  for (const t of ['', '2027-02-31T08:00', '2027-01-02', '2027-01-02T25:00']) expect(instantDe(t).kind).toBe('illisible');
});
it('se lit en français', () => expect(enClair(new Date('2027-01-02T07:00:00Z'))).toBe('samedi 2 janvier à 08:00'));
