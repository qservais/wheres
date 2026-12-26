// Prototype privé (issue 153) : « Le café d'après ». Chaque barista dit où il boit son café son jour de congé, et le portrait renvoie au comptoir suivant.
// Rien ne s'affiche sans autorisation : pas de diffusion, pas d'étape ; pas de citation validée, pas de guillemets ; pas de photo, pas de portrait. Un manque ne se comble jamais.

export type Auth = 'ok' | 'attente' | 'refus';
export type Prep = {
  id: string;
  person: string;
  role: string;
  home: string; // le comptoir où la personne travaille
  next: string; // celui où elle va son jour de congé
  drink: string;
  reason: string; // formulée par le guide, jamais entre guillemets
  quote?: string; // ses mots, relus par elle
  credit?: string; // crédit du portrait
  auth: { diffusion: Auth; quote: Auth; photo: Auth };
};
// suite : le portrait suivant se passe au comptoir recommandé. saut : la série continue ailleurs. fin : dernier portrait.
export type Step = Prep & { n: number; total: number; say: string | null; portrait: string | null; link: 'suite' | 'saut' | 'fin'; follow: Prep | null };

export const AUTH_LABEL: Record<Auth, string> = { ok: 'Accord écrit', attente: 'En attente', refus: 'Refusé' };

export function chain(preps: Prep[]): Step[] {
  const kept = preps.filter((p) => p.auth.diffusion === 'ok');
  return kept.map((p, i) => {
    const follow = kept[i + 1] ?? null;
    return {
      ...p,
      n: i + 1,
      total: kept.length,
      say: p.auth.quote === 'ok' && p.quote?.trim() ? p.quote.trim() : null,
      portrait: p.auth.photo === 'ok' && p.credit?.trim() ? p.credit.trim() : null,
      link: !follow ? 'fin' : follow.home === p.next ? 'suite' : 'saut',
      follow,
    };
  });
}

// La phrase qui se comprend seule : le prochain café et la boisson.
export const pick = (s: Pick<Prep, 'next' | 'drink'>) => `Son jour de congé : ${s.drink} chez ${s.next}`;
export const after = (s: Step) =>
  s.link === 'fin' ? 'Fin de la série' : s.link === 'suite' ? `Portrait suivant : ${s.follow!.person}, chez ${s.follow!.home}` : `La série continue chez ${s.follow!.home}, avec ${s.follow!.person}`;

// Ce qui manque encore avant un essai réel, étape par étape. Un accord sans le texte ou sans le crédit n'est pas prêt : il reste en attente.
export const pending = (preps: Prep[]) =>
  preps.flatMap((p) => {
    const has = { diffusion: true, quote: !!p.quote?.trim(), photo: !!p.credit?.trim() };
    return (['diffusion', 'quote', 'photo'] as const).flatMap((k) => (p.auth[k] !== 'ok' ? [{ id: p.id, person: p.person, what: k, state: p.auth[k] }] : has[k] ? [] : [{ id: p.id, person: p.person, what: k, state: 'attente' as Auth }]));
  });
// Un comptoir dont l'étape n'est pas diffusée reste nommé par le portrait qui le recommande : à trancher avec lui, jamais en silence.
export const cited = (preps: Prep[]) =>
  preps.filter((p) => p.auth.diffusion === 'ok').flatMap((p) => (preps.some((o) => o.home === p.next && o.auth.diffusion !== 'ok') ? [{ person: p.person, next: p.next }] : []));
