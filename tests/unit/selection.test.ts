import { describe, expect, it } from 'vitest';
import type { Times } from '../../src/lib/open-status';
import { guestLines, readSelection, writeSelection, type GuestCafe, type Selection } from '../../src/lib/selection';

// Issue 152 : trois adresses distinctes, rien d'autre dans le lien, et une vue du destinataire relue dans le guide à chaque ouverture.
const KNOWN = ['un', 'deux', 'trois', 'quatre'];
const known = (s: string) => KNOWN.includes(s);
const q = (o: Record<string, string>) => new URLSearchParams(o);
const OK = { a: 'un', ma: 'filtre', b: 'deux', mb: 'brunch', c: 'trois', mc: 'papoter', dessin: 'liege' };
const SEL = (readSelection(q(OK), known) as { selection: Selection }).selection;
const every = (o: string, c: string): Times => ({ h: [0, 1, 2, 3, 4, 5, 6].map((d) => [d, o, c]), x: [] });
const NOW = new Date('2026-12-30T13:00:00Z'); // mercredi, 14 h à Bruxelles
const guide = (over: Record<string, Partial<GuestCafe>> = {}) => (slug: string): GuestCafe | undefined =>
  known(slug) && over[slug]?.slug !== '' ? { slug, status: 'published', times: every('09:00', '18:00'), ...over[slug] } : undefined;

describe('lire une sélection', () => {
  it('exactement trois adresses, un motif chacune, un dessin', () => {
    expect(SEL).toEqual({ picks: [{ slug: 'un', motif: 'filtre' }, { slug: 'deux', motif: 'brunch' }, { slug: 'trois', motif: 'papoter' }], dessin: 'liege' });
    for (const k of Object.keys(OK)) { const { [k]: _, ...rest } = OK as Record<string, string>; expect(readSelection(q(rest), known)).toEqual({ problem: 'incomplet' }); }
    expect(readSelection(q({}), known)).toEqual({ problem: 'incomplet' });
  });
  it('pas de doublon, rien d’inventé', () => {
    expect(readSelection(q({ ...OK, c: 'un' }), known)).toEqual({ problem: 'doublon' });
    expect(readSelection(q({ ...OK, b: 'ailleurs' }), known)).toEqual({ problem: 'inconnu' });
    expect(readSelection(q({ ...OK, mb: 'constructor' }), known)).toEqual({ problem: 'inconnu' });
    expect(readSelection(q({ ...OK, dessin: 'toString' }), known)).toEqual({ problem: 'inconnu' });
  });
  it('remplacer une adresse garde les deux autres ; le lien ne porte que sept valeurs', () => {
    const sp = writeSelection(SEL);
    expect([...sp.keys()].sort()).toEqual(['a', 'b', 'c', 'dessin', 'ma', 'mb', 'mc']);
    sp.set('b', 'quatre');
    expect((readSelection(sp, known) as { selection: Selection }).selection.picks.map((p) => p.slug)).toEqual(['un', 'quatre', 'trois']);
    sp.set('b', 'trois'); // la remplaçante est déjà prise
    expect(readSelection(sp, known)).toEqual({ problem: 'doublon' });
  });
});

describe('côté destinataire', () => {
  const texts = (find: ReturnType<typeof guide>, revoked = false) => guestLines(SEL, find, NOW, revoked)?.map((l) => l.gone ?? l.open.text);
  it('l’horaire du moment, relu à chaque ouverture', () => {
    expect(texts(guide())).toEqual(Array(3).fill('Ouvert jusqu’à 18\u202Fh'));
    // Le guide a changé après la création du lien : la même sélection dit autre chose.
    expect(texts(guide({ un: { times: every('09:00', '13:00') } }))?.[0]).toBe('Fermé · Rouvre demain à 9\u202Fh');
    expect(texts(guide({ un: { times: every('09:00', '14:20') } }))?.[0]).toBe('Ferme dans 20 min');
    expect(texts(guide({ un: { times: { h: [], x: [] } } }))?.[0]).toBe('Horaires à confirmer');
  });
  it('fermeture : pour un temps, pour de bon, ou sortie du guide', () => {
    expect(texts(guide({ deux: { status: 'temp_closed' } }))).toEqual(['Ouvert jusqu’à 18\u202Fh', 'Temporairement fermé', 'Ouvert jusqu’à 18\u202Fh']);
    expect(texts(guide({ deux: { status: 'closed' } }))?.[1]).toBe('closed');
    expect(texts(guide({ deux: { slug: '' } }))?.[1]).toBe('missing');
  });
  it('un lien révoqué ne rend plus rien', () => {
    expect(guestLines(SEL, guide(), NOW, true)).toBeNull();
  });
});
