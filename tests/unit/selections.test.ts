import { describe, expect, it } from 'vitest';
import { adresses, automatique, chevauche, decale, devant, editee, ordre, refus, selectionDuMoment, themeOf, THEMES, type Edition, type SelCafe } from '../../src/lib/selections';
import { cityPages } from '../../src/lib/themes';
import { LECTEURS, place } from '../../src/lib/gestion-selections';
import { creneauLibre } from '../../src/domain/selections';

const DAY = '2026-12-30'; // mercredi
const c = (id: string, o: Partial<SelCafe> = {}): SelCafe => ({ id, name: id, quartier: `q-${id}`, status: 'published', tags: ['patisserie'], photo: {}, times: null, brand: null, ...o });
const e = (o: Partial<Edition> = {}): Edition => ({ id: 's1', theme: 'patisseries', title: 'La pause sucrée', intro: null, pinned: [], excluded: [], featured: false, startsAt: new Date(0), endsAt: null, ...o });
const five = ['a', 'b', 'c', 'd', 'e'].map((id) => c(id)), ids = (l: SelCafe[]) => l.map((x) => x.id);
const pages = (list: SelCafe[]) => new Map([['patisseries', ids(list)]]);

it('chaque thème automatique a sa page de thème', () => {
  const full = five.map((x) => ({ ...x, specialties: [], slug: x.id, lat: 50, lon: 5, tags: THEMES.flatMap((t) => t.tag ?? []) })), hours = full.map((x) => ({ cafeId: x.id, weekday: 6, opens: '09:00', closes: '12:00', verifiedAt: new Date() }));
  const known = cityPages({ slug: 'x', name: 'X', verified: [new Date()] }, full, hours).map((p) => p.path);
  for (const t of THEMES) expect(known).toContain(t.path);
});

describe('ordre des rubriques', () => {
  const sous = ['une', 'rappel', 'selection', 'quartiers'], haut = ['une', 'selection', 'rappel', 'quartiers'];
  it('mise en avant, la sélection passe devant le rappel, jamais devant un bon qui finit', () => {
    for (const rappel of ['premier', 'objectif', undefined]) expect(ordre({ featured: true }, rappel), rappel).toEqual(haut);
    expect(ordre({ featured: true }, 'bon')).toEqual(sous);
    for (const rappel of ['premier', 'objectif', 'bon', undefined]) for (const s of [{ featured: false }, null]) expect(ordre(s, rappel)).toEqual(sous);
    expect([devant({ featured: true }), devant(null, 'premier')]).toEqual([true, false]);
  });
  it('la phrase de l’aperçu dit la même place que l’ordre', () => {
    for (const l of LECTEURS) for (const featured of [true, false]) expect(place({ featured }, l).includes('juste sous la une'), l.id).toBe(ordre({ featured }, l.rappel)[1] === 'selection');
  });
});

describe('dossier de la rédaction', () => {
  it('épinglées dans l’ordre, écartées absentes, places libres automatiques, compte juste', () => {
    const s = editee(e({ pinned: ['d', 'b'], excluded: ['a'] }), five, DAY)!;
    expect(ids(s.apercu)).toEqual(['d', 'b']);
    expect(ids(s.cafes).slice(0, 2)).toEqual(['d', 'b']);
    expect([...ids(s.cafes)].sort()).toEqual(['b', 'c', 'd', 'e']);
    expect([s.n, s.lien]).toEqual([4, 'page']);
  });
  it('une épinglée devenue inadmissible laisse sa place, et on sait pourquoi', () => {
    const list = [c('a', { status: 'temp_closed' }), ...five.slice(1)];
    expect(ids(adresses(e({ pinned: ['a', 'b'] }), list, DAY))[0]).toBe('b');
    expect(refus(themeOf('patisseries'), list[0], DAY)).toBe('fermee');
    expect(refus(themeOf('patisseries'), undefined, DAY)).toBe('absente');
    expect(refus(themeOf('matcha'), five[0], DAY)).toBe('theme');
  });
  it('une adresse déjà en haut de page n’est pas répétée, mais compte toujours', () => {
    const s = editee(e({ pinned: ['d', 'b'] }), five, DAY, new Set(['d']))!;
    expect(ids(s.apercu)).not.toContain('d');
    expect(s.n).toBe(5);
  });
  it('deux adresses : une paire sans page ; une seule : rien', () => {
    expect(editee(e({ theme: null, pinned: ['a', 'b'] }), five, DAY)).toMatchObject({ lien: 'paire', n: 2 });
    expect(editee(e({ theme: null, pinned: ['a', 'zzz'] }), five, DAY)).toBeNull();
  });
  it('l’aperçu ne montre pas deux fois la même maison', () => {
    const list = [c('a', { brand: 'm' }), c('b', { brand: 'm' }), c('c')];
    expect(ids(editee(e({ pinned: ['a', 'b'] }), list, DAY)!.apercu)).toEqual(['a', 'c']);
  });
});

describe('automatique', () => {
  it('suit la page de thème : mêmes adresses, même compte, même ordre', () => {
    const s = automatique(five, DAY, pages(five))!;
    expect(s).toMatchObject({ id: null, theme: 'patisseries', lien: 'theme', n: 5 });
    expect(ids(s.cafes)).toEqual(ids(five));
    expect(ids(s.apercu)).toEqual([...ids(s.apercu)].sort());
    expect(automatique(five, DAY, pages(five))).toEqual(s);
  });
  it('sans page de thème ou sans deux photos : rien', () => {
    expect(automatique(five, DAY, new Map())).toBeNull();
    expect(automatique(five.map((x, i) => ({ ...x, photo: i ? null : {} })), DAY, pages(five))).toBeNull();
  });
  it('dossier devenu trop court : retour au thème de la semaine', () => {
    expect(selectionDuMoment(e({ theme: null, pinned: ['x', 'y'] }), five, DAY, pages(five))).toMatchObject({ id: null, theme: 'patisseries' });
  });
  it('dimanche matin : à partir du jeudi, et selon les horaires de ce dimanche', () => {
    const list = five.map((x, i) => c(x.id, { tags: [], times: { h: [[6, '09:00', '13:00']], x: i === 0 ? [['2027-01-03', '', '']] : [] } })), p = new Map([['ouvert-dimanche', ids(list)]]);
    expect(automatique(list, DAY, p)).toBeNull();
    const s = automatique(list, '2026-12-31', p)!;
    expect(s).toMatchObject({ theme: 'ouvert-dimanche' });
    expect(ids(s.apercu)).not.toContain('a');
  });
});

it('créneaux : fin exclue, décalage de même durée, rien après une sélection sans fin', () => {
  const d = (n: number) => new Date(Date.UTC(2027, 0, n)), s = (a: number, b: number | null) => ({ startsAt: d(a), endsAt: b === null ? null : d(b) });
  expect(chevauche(s(1, 3), s(3, 5))).toBe(false);
  expect(chevauche(s(1, 4), s(3, 5))).toBe(true);
  expect(chevauche(s(9, 10), s(3, null))).toBe(true);
  expect(decale(s(1, 4), s(3, 5))).toEqual(s(5, 8));
  expect(creneauLibre(s(1, 3), [s(2, 5), s(6, 8)])).toEqual(s(8, 10));
  expect(creneauLibre(s(1, 3), [s(2, null)])).toBeNull();
});
