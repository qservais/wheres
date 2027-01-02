import { describe, expect, it } from 'vitest';
import { membreView } from '../../src/domain/accueil-view';

describe('membreView', () => {
  it('bon à finir : la fin est exclue, le dernier jour écrit est la veille', () => {
    const ville = { slug: 'liege', countrySlug: 'belgique' }, m = { une: 'magazine', envies: null, tampon: null, progres: null, selection: null, quartier: null, couverture: null, prenom: null, deuxPas: [],
      rappel: { kind: 'bon', id: 'b1', title: 'Un café', cafe: 'Grain', endsAt: new Date('2027-01-04T23:00:00Z') } }; // minuit le 5 à Liège
    const v = membreView({ ville, day: '2026-12-30', next: null } as never, m as never);
    expect(v.reminder).toMatchObject({ endsAt: '2027-01-04T23:00:00.000Z', lastDay: '2027-01-04' });
  });
});
