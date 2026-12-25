import { describe, expect, it } from 'vitest';
import { verifierLiens } from '../../scripts/ops/_liens';

const L = ['a', 'b', 'c'].map((n) => ({ cle: `lien:${n}:website`, cafe: n, url: `https://${n}.example/` }));
const get = (f: (host: string, essai: number) => number) => { const n: Record<string, number> = {}; return (async (u: string) => { const h = new URL(u).host[0], s = f(h, (n[h] = (n[h] ?? 0) + 1)); if (!s) throw new Error('muet'); return new Response(null, { status: s }); }) as typeof fetch; };

describe('liens du rapport', () => {
  it('cassé après deux essais seulement ; un refus est non vérifiable', async () => {
    expect(await verifierLiens(L, get((h, n) => (h === 'a' ? 404 : h === 'b' ? (n === 1 ? 0 : 200) : 403)), 0)).toEqual({ casses: [L[0]], nonVerifiables: 1 });
  });
  it('connexion coupée : aucun café accusé', async () => {
    expect(await verifierLiens(L, get(() => 0), 0)).toEqual({ casses: [], nonVerifiables: 3 });
  });
});
