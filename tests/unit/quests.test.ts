import { describe, expect, it } from 'vitest';
import { questFor, type QuestCafe } from '../../src/domain/quests';

const cafe = (id: string, quartier: string | null = null, tags: string[] = [], isNew = false): QuestCafe => ({ id, quartier, tags, isNew });
// Petit guide : 3 quartiers, deux envies, un café « Nouveau ! », un café sans quartier.
const GUIDE = [
  cafe('a', 'Centre', ['brunch']), cafe('b', 'Centre'), cafe('c', 'Outremeuse', ['matcha']), cafe('d', 'Outremeuse', ['brunch'], true),
  cafe('e', 'Guillemins', ['filtre']), cafe('f', 'Guillemins'), cafe('g'),
];
const WEEKS = Array.from({ length: 120 }, (_, i) => `${2026 + Math.floor(i / 52)}-W${(i % 52) + 1}`);
const byId = new Map(GUIDE.map((c) => [c.id, c]));

describe('quête de la semaine', () => {
  it('même semaine, mêmes faits : même quête, quel que soit l’ordre du guide', () => {
    const known = new Set(['a']);
    for (const w of WEEKS.slice(0, 20)) {
      const q = questFor(w, GUIDE, known)!;
      expect(questFor(w, [...GUIDE].reverse(), new Set(known))).toEqual(q);
    }
  });

  it('d’une semaine à l’autre, les cinq gabarits sortent', () => {
    const kinds = new Set(WEEKS.map((w) => questFor(w, GUIDE, new Set(['a']))!.kind));
    expect([...kinds].sort()).toEqual(['envie', 'new', 'nouveau', 'quartier', 'retour']);
  });

  it('toujours faisable : au moins un café ouvert y répond, et il respecte le gabarit', () => {
    const passports = [['a'], ['a', 'c', 'e'], ['a', 'b', 'c', 'd', 'e', 'f'], ['g'], GUIDE.map((c) => c.id)];
    for (const ids of passports) for (const w of WEEKS) {
      const known = new Set(ids), q = questFor(w, GUIDE, known)!;
      expect(q.cafeIds.size, `${w} ${ids}`).toBeGreaterThan(0);
      for (const id of q.cafeIds) {
        const c = byId.get(id)!;
        expect(known.has(id), `${q.kind} ${id}`).toBe(q.kind === 'retour'); // seul « retour » vise un café déjà au passeport
        if (q.kind === 'nouveau') expect(c.isNew).toBe(true);
        if (q.kind === 'quartier') expect(ids.some((k) => byId.get(k)!.quartier === c.quartier)).toBe(false); // quartier sans aucun tampon
      }
      if (q.kind === 'quartier') expect(new Set([...q.cafeIds].map((id) => byId.get(id)!.quartier)).size).toBe(1);
      if (q.kind === 'envie') expect(GUIDE.filter((c) => q.cafeIds.has(c.id)).every((c) => c.tags.some((t) => q.href.includes(`tag=${t}`)))).toBe(true);
    }
  });

  it('repli : passeport vide → un café jamais visité ; tout visité → un retour ; guide vide → pas de quête', () => {
    for (const w of WEEKS) {
      expect(questFor(w, GUIDE, new Set())).toMatchObject({ kind: 'new', href: '/fr/explore/?nonvisites=1', cta: 'Voir les cafés qui comptent' });
      expect(questFor(w, GUIDE, new Set(GUIDE.map((c) => c.id)))).toMatchObject({ kind: 'retour', href: '/fr/passport/journal/?vue=cafes' });
    }
    expect(questFor('2026-W52', [], new Set(['a']))).toBeNull();
    // Un café du passeport qui a fermé ne fait pas un retour possible.
    expect(questFor('2026-W52', GUIDE.slice(1), new Set(['a']))!.kind).toBe('new');
  });

  it('liens vers les cafés qui comptent : filtres d’Explorer, jamais un quartier où le membre a déjà un tampon', () => {
    const seen = new Map(WEEKS.map((w) => { const q = questFor(w, GUIDE, new Set(['a']))!; return [q.kind, q] as const; }));
    expect(seen.get('quartier')!.href).toMatch(/^\/fr\/explore\/\?q=(Outremeuse|Guillemins)&nonvisites=1$/);
    expect(seen.get('quartier')!.label).toMatch(/quartier (Outremeuse|Guillemins)/);
    expect(seen.get('envie')!.href).toMatch(/^\/fr\/explore\/\?tag=(brunch|matcha|filtre)&nonvisites=1$/);
    expect([...seen.get('nouveau')!.cafeIds]).toEqual(['d']);
    expect(seen.get('nouveau')).toMatchObject({ href: '/fr/explore/', cta: 'Explorer' }); // pas de filtre « Nouveau ! » : on ne promet pas une liste triée
  });
});
