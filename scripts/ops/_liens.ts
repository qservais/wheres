// Les liens des fiches répondent-ils encore ?
import type { Lien } from '../../src/domain/ops/controle';

type Etat = 'ok' | 'cassé' | 'non vérifiable';
async function essai(url: string, get: typeof fetch): Promise<Etat | 'muet'> {
  try {
    const r = await get(url, { redirect: 'follow', signal: AbortSignal.timeout(10_000) });
    await r.body?.cancel();
    return r.status === 404 || r.status === 410 ? 'cassé' : r.ok ? 'ok' : 'non vérifiable';
  } catch { return 'muet'; }
}
/** Deux essais espacés avant de dire « cassé ». Presque tous muets : c'est la connexion du Mac, pas les cafés. */
export async function verifierLiens(list: Lien[], get: typeof fetch = fetch, pause = 5_000) {
  const passe = async (todo: Lien[]) => {
    const out: (Etat | 'muet')[] = [], next = todo.entries();
    await Promise.all(Array.from({ length: 6 }, async () => { for (const [i, l] of next) out[i] = await essai(l.url, get); }));
    return out;
  };
  const first = await passe(list), doubt = list.filter((_, i) => first[i] === 'cassé' || first[i] === 'muet');
  if (doubt.length) await new Promise((r) => setTimeout(r, pause));
  const second = await passe(doubt), offline = list.length > 1 && second.filter((e) => e === 'muet').length > list.length / 2;
  const casses = offline ? [] : doubt.filter((_, i) => second[i] === 'cassé' || second[i] === 'muet');
  return { casses, nonVerifiables: offline ? list : [...list.filter((_, i) => first[i] === 'non vérifiable'), ...doubt.filter((_, i) => second[i] === 'non vérifiable')] };
}
