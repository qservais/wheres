import { describe, expect, it } from 'vitest';
import { derniereBoisson, unVerre, type Passage } from '../../src/lib/ticket-court';
import { CAS, JOURNAL, MAINTENANT, ticketFictif } from '../../src/lib/ticket-court-demo';

// Prototype de l'issue 151 : le rappel « Comme la dernière fois ? » ne vient que du même membre, à la même adresse, avant ce passage.
const p = (membre: string, adresse: string, le: string, boisson: Passage['boisson']): Passage => ({ membre, adresse, le, boisson });
const J = [
  p('a', 'x1', '2026-12-01T09:00:00Z', 'espresso'),
  p('a', 'x1', '2026-12-08T09:00:00Z', 'filtre'),
  p('a', 'x1', '2026-12-15T09:00:00Z', null),
  p('a', 'x2', '2026-12-10T09:00:00Z', 'matcha'),
  p('b', 'x1', '2026-12-16T09:00:00Z', 'latte'),
];

describe('derniereBoisson', () => {
  it('rappelle la dernière boisson renseignée, en sautant un passage sans boisson', () => expect(derniereBoisson(J, 'a', 'x1', '2026-12-20T00:00:00Z')).toBe('filtre'));
  it('ne lit que ce qui précède ce passage', () => {
    expect(derniereBoisson(J, 'a', 'x1', '2026-12-08T09:00:00Z')).toBe('espresso');
    expect(derniereBoisson(J, 'a', 'x1', '2026-12-01T09:00:00Z')).toBeNull();
  });
  it('premier passage : rien', () => expect(derniereBoisson(J, 'a', 'x3', '2026-12-20T00:00:00Z')).toBeNull());
  it('une autre adresse ne suggère rien ici, et inversement', () => {
    expect(derniereBoisson(J, 'a', 'x2', '2026-12-20T00:00:00Z')).toBe('matcha');
    expect(derniereBoisson(J.filter((x) => x.adresse !== 'x2'), 'a', 'x2', '2026-12-20T00:00:00Z')).toBeNull();
  });
  it('un autre compte ne voit pas la boisson du premier', () => {
    expect(derniereBoisson(J, 'b', 'x1', '2026-12-16T09:00:00Z')).toBeNull();
    expect(derniereBoisson(J, 'b', 'x1', '2026-12-20T00:00:00Z')).toBe('latte');
  });
  it('des passages sans boisson : rien à deviner', () => expect(derniereBoisson([p('a', 'x1', '2026-12-01T09:00:00Z', null)], 'a', 'x1', '2026-12-20T00:00:00Z')).toBeNull());
  it('« Autre » ne nomme rien : pas de rappel, sans remonter à une boisson plus ancienne', () =>
    expect(derniereBoisson([...J, p('a', 'x1', '2026-12-18T09:00:00Z', 'autre')], 'a', 'x1', '2026-12-20T00:00:00Z')).toBeNull());
  it('l’ordre du journal ne compte pas', () => expect(derniereBoisson([...J].reverse(), 'a', 'x1', '2026-12-20T00:00:00Z')).toBe('filtre'));
});

describe('journal fictif', () => {
  const last = (cas: keyof typeof CAS) => derniereBoisson(JOURNAL, CAS[cas].membre, CAS[cas].adresse, MAINTENANT);
  it('un seul cas rappelle une boisson', () =>
    expect(Object.fromEntries(Object.keys(CAS).map((c) => [c, last(c as keyof typeof CAS)]))).toEqual({ premier: null, retour: 'espresso', 'sans-boisson': null, 'autre-adresse': null, 'autre-compte': null }));
  it('le ticket fictif dit le gain du résultat, et rien sans tampon lors d’un retour', () => {
    expect(ticketFictif('premier', 'confirmed').total).toBe(50);
    expect(ticketFictif('retour', 'confirmed').total).toBe(30);
    expect(ticketFictif('retour', 'declared').lines).toEqual([]);
    expect(ticketFictif('premier', 'far').total).toBe(5);
  });
});

it('unVerre', () => {
  expect(unVerre('espresso')).toBe('un espresso');
  expect(unVerre('filtre')).toBe('un café filtre');
});
