import { describe, expect, it } from 'vitest';
import { after, chain, cited, pending, pick } from '../../src/lib/cafe-dapres';
import { CASES, DEMO } from '../../src/lib/cafe-dapres-demo';

// Issue 153 : la chaîne A vers B puis B vers C, et ce qu'elle devient quand une autorisation manque. Rien n'est jamais inventé à la place.
describe('le café d’après', () => {
  it('A vers B, B vers C, puis une fin claire ; café et boisson se lisent seuls', () => {
    const c = chain(DEMO);
    expect(c.map((s) => [s.n, s.total, s.link])).toEqual([[1, 3, 'suite'], [2, 3, 'suite'], [3, 3, 'fin']]);
    expect(c[0].follow?.home).toBe(c[0].next);
    expect(pick(c[0])).toBe('Son jour de congé : un filtre du moment chez Comptoir Bravo');
    expect(after(c[0])).toBe('Portrait suivant : Bao, chez Comptoir Bravo');
    expect(after(c[2])).toBe('Fin de la série');
    expect(pending(DEMO)).toEqual([]);
    expect(cited(DEMO)).toEqual([]);
  });

  it('citation refusée : plus de guillemets, le choix reste', () => {
    const [a, b] = chain(CASES.refus.change(DEMO));
    expect(a.say).toBeNull();
    expect(pick(a)).toContain('Comptoir Bravo');
    expect(b.say).not.toBeNull();
    // Une citation autorisée mais vide ne s'affiche pas non plus.
    expect(chain([{ ...DEMO[0], quote: '  ' }])[0].say).toBeNull();
    expect(pending([{ ...DEMO[0], quote: '  ', credit: undefined }]).map((t) => [t.what, t.state])).toEqual([['quote', 'attente'], ['photo', 'attente']]);
  });

  it('photo indisponible : pas de portrait ni de crédit, même si un crédit traîne', () => {
    expect(chain(CASES.photo.change(DEMO))[1].portrait).toBeNull();
    expect(chain([{ ...DEMO[0], auth: { ...DEMO[0].auth, photo: 'attente' } }])[0].portrait).toBeNull();
  });

  it('étape retirée : la série se renumérote et dit qu’elle continue ailleurs', () => {
    const c = chain(CASES.retrait.change(DEMO));
    expect(c.map((s) => [s.id, s.n, s.total, s.link])).toEqual([['a', 1, 2, 'saut'], ['c', 2, 2, 'fin']]);
    expect(after(c[0])).toBe('La série continue chez Comptoir Charlie, avec Carmen');
    expect(pending(CASES.retrait.change(DEMO))).toEqual([{ id: 'b', person: 'Bao', what: 'diffusion', state: 'refus' }]);
    // Le comptoir de l'étape retirée reste nommé par Alix : la page le dit.
    expect(cited(CASES.retrait.change(DEMO))).toEqual([{ person: 'Alix', next: 'Comptoir Bravo' }]);
  });

  it('aucun accord : aucune étape, tout reste à demander', () => {
    const none = CASES.vide.change(DEMO);
    expect(chain(none)).toEqual([]);
    expect(pending(none)).toHaveLength(9);
    expect(chain([DEMO[1]])[0]).toMatchObject({ n: 1, total: 1, link: 'fin' });
  });
});
