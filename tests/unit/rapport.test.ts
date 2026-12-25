import { describe, expect, it } from 'vitest';
import { verifierLiens } from '../../scripts/ops/_liens';
import { comparer } from '../../src/domain/ops/controle';

const L = ['a', 'b', 'c'].map((n) => ({ cle: `lien:${n}:website`, cafe: n, url: `https://${n}.example/` }));
const get = (f: (host: string, essai: number) => number) => { const n: Record<string, number> = {}; return (async (u: string) => { const h = new URL(u).host[0], s = f(h, (n[h] = (n[h] ?? 0) + 1)); if (!s) throw new Error('muet'); return new Response(null, { status: s }); }) as typeof fetch; };

describe('liens du rapport', () => {
  it('cassé après deux essais seulement ; un refus est non vérifiable', async () => {
    expect(await verifierLiens(L, get((h, n) => (h === 'a' ? 404 : h === 'b' ? (n === 1 ? 0 : 200) : 403)), 0)).toEqual({ casses: [L[0]], nonVerifiables: [L[2]] });
  });
  it('connexion coupée : aucun café accusé', async () => {
    expect(await verifierLiens(L, get(() => 0), 0)).toEqual({ casses: [], nonVerifiables: L });
  });
});

describe('depuis le rapport précédent', () => {
  it('seul ce qui a disparu est réglé ; un lien muet reste suivi sans redevenir nouveau', () => {
    const avant = ['sans-photo:a', 'sans-photo:b', 'lien:c:website', 'ferie:2026-12-25:a', 'ferie:2027-01-01:a'];
    const r = comparer(avant, ['sans-texte:z'], ['sans-photo:b'], ['lien:c:website', 'lien:d:website'], '2026-12-28');
    expect(r).toEqual({ cles: ['sans-texte:z', 'lien:c:website'], nouvelles: ['sans-texte:z'], reglees: ['sans-photo:a', 'ferie:2027-01-01:a'] });
    expect(comparer(r.cles, ['lien:c:website'], [], [], '2027-01-04').nouvelles).toEqual([]);
  });
});
