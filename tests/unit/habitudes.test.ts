import { describe, expect, it } from 'vitest';
import { commeDhab, decouverte, habitudes, intentions, suggestion, type Cafe, type Visit } from '../../src/lib/habitudes';
import type { Times } from '../../src/lib/open-status';

// Issue 189. Données fictives. Mardi 15/12/2026, 9 h à Bruxelles (8 h UTC, heure d'hiver). Vendredi 25/12/2026 est férié.
const NOW = new Date('2026-12-15T08:00:00Z');
const MARDIS = ['2026-12-08', '2026-12-01', '2026-11-24', '2026-11-17', '2026-11-10', '2026-11-03'];
const every = (o = '08:00', c = '18:00'): Times => ({ h: [0, 1, 2, 3, 4, 5, 6].map((d) => [d, o, c]), x: [] });
const cafe = (id: string, quartier = 'Outremeuse', over: Partial<Cafe> = {}): Cafe => ({ id, quartier, status: 'published', times: every(), ...over });
const CAFES = [cafe('a'), cafe('b'), cafe('c'), cafe('d', 'Le Carré')];
/** Un tampon confirmé sur place à l'heure UTC donnée (8 h UTC = 9 h en hiver). */
const tampon = (cafeId: string, on: string, utc = '08:00', drink: string | null = null): Visit => ({ cafeId, visitedOn: on, confirmation: 'confirmed', retro: null, drink, confirmedAt: new Date(`${on}T${utc}:00Z`) });
const trois = (id: string, days = MARDIS.slice(0, 3)) => days.map((d) => tampon(id, d));

describe('aucune habitude inventée', () => {
  it('historique vide ou insuffisant', () => {
    expect(commeDhab([], CAFES, NOW)).toBeNull();
    expect(commeDhab(trois('a').slice(0, 2), CAFES, NOW)).toBeNull();
    expect(decouverte([], CAFES, NOW)).toBeNull();
  });
  it('trois jours dans un café, mais ni ce jour ni cette heure', () => {
    // Trois samedis à 15 h : rien à dire un mardi à 9 h.
    expect(commeDhab(['2026-12-12', '2026-12-05', '2026-11-28'].map((d) => tampon('a', d, '14:00')), CAFES, NOW)).toBeNull();
  });
  it('répétition le même jour : un jour compte une fois, et rien après un passage aujourd’hui', () => {
    expect(commeDhab([tampon('a', MARDIS[0]), tampon('a', MARDIS[0], '09:00'), tampon('a', MARDIS[0], '10:00')], CAFES, NOW)).toBeNull();
    expect(commeDhab([...trois('a'), tampon('a', '2026-12-15', '06:30')], CAFES, NOW)).toBeNull();
  });
  it('suppression d’une visite : l’habitude tombe avec elle', () => {
    const v = trois('a');
    expect(commeDhab(v, CAFES, NOW)?.cafeId).toBe('a');
    expect(commeDhab(v.slice(1), CAFES, NOW)).toBeNull();
  });
  it('historique contradictoire : deux cafés au coude à coude, aucun des deux', () => {
    const v = [...trois('a', [MARDIS[0], MARDIS[2], MARDIS[4]]), ...trois('b', [MARDIS[1], MARDIS[3], MARDIS[5]])];
    expect(habitudes(v, CAFES, NOW)).toHaveLength(2);
    expect(commeDhab(v, CAFES, NOW)).toBeNull();
  });
  it('des passages sans rapport avec ce jour ni cette heure ne font pas une habitude du moment', () => {
    // « b » : tous les jours à 15 h depuis deux semaines, dont deux mardis. « a » : quatre mardis à 9 h. Mardi 9 h, c'est « a ».
    const tous = Array.from({ length: 14 }, (_, i) => tampon('b', new Date(Date.parse('2026-12-14T12:00:00Z') - i * 864e5).toISOString().slice(0, 10), '14:00'));
    expect(commeDhab([...tous, ...trois('a', MARDIS.slice(0, 4))], CAFES, NOW)).toMatchObject({ cafeId: 'a', kind: 'jour+creneau', n: 4 });
  });
});

describe('une habitude, avec sa raison', () => {
  it('trois mardis à 9 h, et la boisson dite deux fois', () => {
    const v = [tampon('a', MARDIS[0], '08:00', 'cappuccino'), tampon('a', MARDIS[1], '08:20', 'cappuccino'), tampon('a', MARDIS[2], '07:40', 'filtre')];
    expect(commeDhab(v, CAFES, NOW)).toMatchObject({ cafeId: 'a', kind: 'jour+creneau', n: 3, raison: '3 tampons un mardi à cette heure-ci en trois mois', boisson: 'cappuccino', ouvert: true });
  });
  it('boisson : jamais devinée sur une égalité ni sur « autre »', () => {
    const v = [tampon('a', MARDIS[0], '08:00', 'latte'), tampon('a', MARDIS[1], '08:00', 'filtre'), tampon('a', MARDIS[2], '08:00', 'autre'), tampon('a', MARDIS[3], '08:00', 'autre')];
    expect(commeDhab(v, CAFES, NOW)?.boisson).toBeNull();
  });
  it('fuseau : 9 h à Bruxelles, été comme hiver', () => {
    // 7 h UTC en octobre (heure d'été) et 8 h UTC en décembre : la même heure au comptoir.
    const v = [tampon('a', '2026-10-13', '07:00'), tampon('a', '2026-10-20', '07:00'), tampon('a', MARDIS[0], '08:00')];
    expect(commeDhab(v, CAFES, NOW)).toMatchObject({ kind: 'jour+creneau', n: 3 });
  });
  it('heure réelle ou passage antidaté', () => {
    // Visites passées datées au jour : le mardi est vrai, l'heure non.
    const passes: Visit[] = MARDIS.slice(0, 3).map((d) => ({ cafeId: 'a', visitedOn: d, confirmation: 'declared', retro: 'day', drink: null, confirmedAt: null }));
    expect(commeDhab(passes, CAFES, NOW)).toMatchObject({ kind: 'jour', n: 3, raison: '3 passages un mardi en trois mois' });
    // Au mois ou sans date : ni jour ni heure, donc rien.
    expect(commeDhab(passes.map((v) => ({ ...v, retro: 'month' as const })), CAFES, NOW)).toBeNull();
    expect(commeDhab(passes.map((v) => ({ ...v, retro: 'unknown' as const })), CAFES, NOW)).toBeNull();
    // Confirmée le lendemain de la visite, à 9 h pile : ce n'est pas l'heure du passage.
    const lendemain = MARDIS.slice(0, 3).map((d) => ({ ...tampon('a', d), confirmedAt: new Date(Date.parse(`${d}T08:00:00Z`) + 864e5) }));
    expect(commeDhab(lendemain, CAFES, NOW)).toMatchObject({ kind: 'jour', n: 3 });
  });
});

describe('ouvert pour sûr, sinon rien', () => {
  const vendredis = ['2026-12-18', '2026-12-11', '2026-12-04'].map((d) => tampon('a', d));
  it('jour férié sans annonce', () => {
    expect(commeDhab(vendredis, CAFES, new Date('2026-12-25T08:00:00Z'))).toBeNull();
  });
  it('fermé à cette heure, jour particulier, fermé pour un temps, fermé pour de bon', () => {
    const v = trois('a');
    expect(habitudes(v, [cafe('a', 'x', { times: every('12:00', '18:00') })], NOW)).toMatchObject([{ cafeId: 'a', ouvert: false }]);
    expect(commeDhab(v, [cafe('a', 'x', { times: every('12:00', '18:00') })], NOW)).toBeNull();
    expect(commeDhab(v, [cafe('a', 'x', { times: every('08:00', '09:20') })], NOW)).toBeNull(); // ferme dans 20 min
    expect(commeDhab(v, [cafe('a', 'x', { times: { ...every(), x: [['2026-12-15', '08:00', '18:00']] } })], NOW)).toBeNull();
    expect(commeDhab(v, [cafe('a', 'x', { times: { h: [], x: [] } })], NOW)).toBeNull(); // horaires inconnus
    expect(commeDhab(v, [cafe('a', 'x', { times: null })], NOW)).toBeNull();
    expect(habitudes(v, [cafe('a', 'x', { status: 'closed' })], NOW)).toEqual([]);
    expect(habitudes(v, [], NOW)).toEqual([]); // plus au guide
  });
  it('l’habituel est fermé : l’habitude suivante, si elle est nette', () => {
    const v = [...trois('a'), ...trois('b', MARDIS.slice(3))];
    expect(commeDhab(v, CAFES, NOW)?.cafeId).toBe('a');
    const ferme = cafe('a', 'x', { times: every('12:00', '18:00') });
    expect(commeDhab(v, [ferme, cafe('b')], NOW)?.cafeId).toBe('b');
    // Deux suivantes à égalité : aucune, quel que soit l'ordre du journal.
    const egal = [...trois('a'), ...trois('b', MARDIS.slice(3)), ...trois('c', MARDIS.slice(3))];
    expect(commeDhab(egal, [ferme, cafe('b'), cafe('c')], NOW)).toBeNull();
    expect(commeDhab(egal.toReversed(), [ferme, cafe('b'), cafe('c')], NOW)).toBeNull();
  });
});

describe('le membre garde la main', () => {
  it('deux comptes à la suite : rien ne passe de l’un à l’autre', () => {
    expect(commeDhab(trois('a'), CAFES, NOW)?.cafeId).toBe('a');
    expect(commeDhab(trois('b'), CAFES, NOW)?.cafeId).toBe('b');
    expect(commeDhab([], CAFES, NOW)).toBeNull();
  });
  it('refus de personnalisation, puis remise à zéro sans toucher au journal', () => {
    const v = trois('a'), copie = structuredClone(v);
    expect(commeDhab(v, CAFES, NOW, { off: true })).toBeNull();
    expect(decouverte(v, CAFES, NOW, { off: true })).toBeNull();
    expect(commeDhab(v, CAFES, NOW, { since: MARDIS[0] })).toBeNull();
    expect(commeDhab(v, CAFES, NOW, { since: MARDIS[3] })?.cafeId).toBe('a');
    expect(v).toEqual(copie);
  });
});

describe('découverte dans le quartier visité', () => {
  it('la première adresse du guide jamais visitée, ouverte, dans le quartier habituel', () => {
    const v = [tampon('a', MARDIS[0]), tampon('a', MARDIS[1]), tampon('b', MARDIS[2])];
    expect(decouverte(v, CAFES, NOW)).toEqual({ cafeId: 'c', quartier: 'Outremeuse', raison: 'Pas encore dans ton passeport, dans ton quartier habituel' });
    // Fermée : on ne propose pas le quartier d'à côté pour autant.
    expect(decouverte(v, [cafe('a'), cafe('b'), cafe('c', 'Outremeuse', { times: null }), cafe('d', 'Le Carré')], NOW)).toBeNull();
    // Déjà au passeport, même en souvenir sans date : ce n'est plus une découverte.
    expect(decouverte([...v, { ...tampon('c', '2026-01-01'), retro: 'unknown' }], CAFES, NOW)).toBeNull();
  });
  it('deux jours dans un quartier ne font pas un quartier habituel', () => {
    expect(decouverte([tampon('a', MARDIS[0]), tampon('b', MARDIS[0]), tampon('a', MARDIS[1])], CAFES, NOW)).toBeNull();
  });
});

// Issue 190 : ce qu'Explorer montre. Une adresse au plus, et rien plutôt qu'une adresse douteuse.
describe('suggestion d’Explorer', () => {
  const tard = every('10:00', '18:00'); // fermé à 9 h
  const note = (cafeId: string, minutesAvant: number): Visit => ({ cafeId, visitedOn: '2026-12-15', confirmation: 'declared', retro: null, drink: null, confirmedAt: null, createdAt: new Date(+NOW - minutesAvant * 60_000) });
  it('sans habitude du moment : rien, même si une découverte existe', () => {
    const v = ['2026-12-12', '2026-12-05', '2026-11-28'].map((d) => tampon('a', d, '14:00'));
    expect(decouverte(v, CAFES, NOW)?.cafeId).toBe('b');
    expect(suggestion(v, CAFES, NOW)).toBeNull();
    expect(suggestion([], CAFES, NOW)).toBeNull();
  });
  it('l’habituel est ouvert : lui, avec sa raison et sa boisson', () => {
    const v = MARDIS.slice(0, 3).map((d) => tampon('a', d, '08:00', 'filtre'));
    expect(suggestion(v, CAFES, NOW)).toEqual({ cafeId: 'a', raison: '3 tampons un mardi à cette heure-ci en trois mois', boisson: 'filtre', ferme: null });
  });
  it('l’habituel n’est pas ouvert pour sûr : l’habitude suivante, et on dit lequel est fermé', () => {
    const cafes = [cafe('a', 'Outremeuse', { times: tard }), ...CAFES.slice(1)];
    expect(suggestion([...trois('a', MARDIS.slice(0, 4)), ...trois('b')], cafes, NOW)).toMatchObject({ cafeId: 'b', ferme: 'a' });
  });
  it('l’habituel fermé, pas d’autre habitude : une découverte de son quartier', () => {
    const cafes = [cafe('a', 'Outremeuse', { times: tard }), ...CAFES.slice(1)];
    expect(suggestion(trois('a'), cafes, NOW)).toEqual({ cafeId: 'b', raison: 'Pas encore dans ton passeport, dans ton quartier habituel', boisson: null, ferme: 'a' });
  });
  it('l’habituel fermé et rien d’ouvert autour : rien', () => {
    expect(suggestion(trois('a'), CAFES.map((c) => ({ ...c, times: tard })), NOW)).toBeNull();
  });
  it('l’habituel fermé et deux autres habitudes au coude à coude : rien, pas de découverte à leur place', () => {
    const cafes = [cafe('a', 'Outremeuse', { times: tard }), cafe('b'), cafe('c'), cafe('e'), cafe('d', 'Le Carré')];
    const v = [...trois('a', MARDIS.slice(0, 5)), ...trois('b', [MARDIS[0], MARDIS[2], MARDIS[4]]), ...trois('c', [MARDIS[1], MARDIS[3], MARDIS[5]])];
    expect(decouverte(v, cafes, NOW)?.cafeId).toBe('e');
    expect(suggestion(v, cafes, NOW)).toBeNull();
  });
  it('deux habitudes au coude à coude : rien', () => {
    expect(suggestion([...trois('a', [MARDIS[0], MARDIS[2], MARDIS[4]]), ...trois('b', [MARDIS[1], MARDIS[3], MARDIS[5]])], CAFES, NOW)).toBeNull();
  });
  it('rien dans les deux heures qui suivent un tampon ou une visite notée, dans n’importe quel café', () => {
    expect(suggestion([...trois('a'), note('d', 30)], CAFES, NOW)).toBeNull();
    expect(suggestion([...trois('a'), tampon('d', '2026-12-15', '07:30')], CAFES, NOW)).toBeNull();
    expect(suggestion([...trois('a'), note('d', 119)], CAFES, NOW)).toBeNull();
    expect(suggestion([...trois('a'), note('d', 121)], CAFES, NOW)?.cafeId).toBe('a');
  });
  it('refus des suggestions : rien', () => {
    expect(suggestion(trois('a'), CAFES, NOW, { off: true })).toBeNull();
  });
});

// Issue 191 : trois envies depuis la suggestion, sur les mêmes données.
describe('trois envies : comme d’hab, un peu différent, surprends-moi', () => {
  const VILLE = [cafe('a'), cafe('b'), cafe('c', 'Outremeuse', { tags: ['matcha'] }), cafe('d', 'Le Carré'), cafe('e', 'Le Carré'), cafe('f', 'Le Carré', { tags: ['matcha'] })];
  const matcha = [tampon('a', MARDIS[0], '08:00', 'matcha'), tampon('a', MARDIS[1], '08:00', 'matcha'), tampon('a', MARDIS[2])];
  it('rien sans suggestion', () => {
    expect(intentions([], VILLE, NOW)).toBeNull();
    expect(intentions(matcha, VILLE, NOW, { off: true })).toBeNull();
  });
  it('trois adresses différentes, chacune avec un fait vérifiable', () => {
    const r = intentions(matcha, VILLE, NOW)!;
    expect(r.dhab.cafeId).toBe('a');
    // Sa boisson est à la carte de « c » et de « f » : l'inédite de son quartier d'abord.
    expect(r.different).toEqual({ cafeId: 'c', raison: 'Pas encore dans ton passeport. On y sert du matcha, comme tu en prends souvent' });
    expect(r.surprise?.raison).toBe('Pas encore dans ton passeport, hors de ton quartier habituel');
    expect(['d', 'e', 'f']).toContain(r.surprise!.cafeId);
    expect(new Set([r.dhab.cafeId, r.different!.cafeId, r.surprise!.cafeId]).size).toBe(3);
  });
  it('aucune boisson inventée : sans boisson dite deux fois, ou sans étiquette au guide, le quartier explique', () => {
    expect(intentions(trois('a'), VILLE, NOW)!.different).toEqual({ cafeId: 'b', raison: 'Pas encore dans ton passeport, dans ton quartier habituel' });
    const latte = matcha.map((v) => ({ ...v, drink: v.drink && 'latte' }));
    expect(intentions(latte, VILLE, NOW)!.different?.cafeId).toBe('b');
  });
  it('plus d’inédit dans son quartier : « un peu différent » reste chez lui, la surprise garde l’inédit', () => {
    // « b » et « c » déjà visités (souvenirs sans date) : les inédits sont au Carré, loin de ses goûts connus.
    const vu = (id: string): Visit => ({ cafeId: id, visitedOn: '2026-01-01', confirmation: 'declared', retro: 'unknown', drink: null, confirmedAt: null });
    const r = intentions([...trois('a'), vu('b'), vu('c')], VILLE, NOW)!;
    expect(r.different).toEqual({ cafeId: 'b', raison: 'Dans ton passeport, dans ton quartier habituel, mais pas dans tes habitudes' });
    expect(['d', 'e', 'f']).toContain(r.surprise!.cafeId);
  });
  it('la surprise ne se répète pas d’un mardi au suivant, et ne change pas parce qu’un autre café ouvre', () => {
    const mardis = [0, 1, 2].map((i) => intentions(matcha, VILLE, new Date(+NOW + i * 7 * 864e5))!.surprise!.cafeId);
    expect(new Set(mardis).size).toBe(3);
    // « g » ouvre à 9 h 30 : à 9 h 00 comme à 9 h 40, la surprise est la même tant que la sienne est ouverte.
    const ville = [...VILLE, cafe('g', 'Le Carré', { times: every('09:30', '18:00') })], at = (min: number) => intentions(matcha, ville, new Date(+NOW + min * 60_000))!.surprise!.cafeId;
    expect(at(40)).toBe(at(0));
  });
  it('un café où il passe souvent un autre jour n’est ni « différent » ni une surprise', () => {
    const samedis = ['2026-12-12', '2026-12-05', '2026-11-28'].map((on) => tampon('b', on, '14:00'));
    const r = intentions([...trois('a'), ...samedis], [cafe('a'), cafe('b')], NOW)!;
    expect(r).toMatchObject({ different: null, surprise: null });
  });
  it('habituel fermé : la suggestion est une découverte, les deux autres envies en donnent d’autres', () => {
    const ville = VILLE.map((c) => (c.id === 'a' ? { ...c, times: every('12:00', '18:00') } : c)), r = intentions(trois('a'), ville, NOW)!;
    expect(r.dhab).toMatchObject({ cafeId: 'b', ferme: 'a' });
    expect(r.different?.cafeId).toBe('c');
    expect(new Set([r.dhab.cafeId, r.different!.cafeId, r.surprise!.cafeId]).size).toBe(3);
  });
  it('café sans quartier : on ne dit pas « hors de ton quartier »', () => {
    expect(intentions(trois('a'), [cafe('a'), { ...cafe('z'), quartier: null }], NOW)!.surprise).toEqual({ cafeId: 'z', raison: 'Pas encore dans ton passeport' });
  });
  it('remise à zéro : rien avant de nouvelles habitudes', () => {
    expect(intentions(matcha, VILLE, NOW, { since: MARDIS[0] })).toBeNull();
  });
  it('aucune adresse fermée, retirée ou visitée aujourd’hui', () => {
    const ville = VILLE.map((c) => (c.id === 'c' ? { ...c, status: 'closed' } : c.id === 'd' ? { ...c, times: null } : c.id === 'e' ? { ...c, times: every('12:00', '18:00') } : c));
    const r = intentions([...matcha, { ...tampon('f', '2026-12-15', '06:00'), confirmedAt: null, confirmation: 'declared', createdAt: new Date('2026-12-15T05:00:00Z') }], ville, NOW)!;
    expect(r.different).toEqual({ cafeId: 'b', raison: 'Pas encore dans ton passeport, dans ton quartier habituel' });
    expect(r.surprise).toBeNull(); // épuisé : plus rien d'ouvert pour sûr
  });
  it('épuisement : une seule adresse ouverte, les deux autres envies sont vides', () => {
    expect(intentions(trois('a'), [cafe('a')], NOW)).toEqual({ dhab: expect.objectContaining({ cafeId: 'a' }), different: null, surprise: null });
  });
});
