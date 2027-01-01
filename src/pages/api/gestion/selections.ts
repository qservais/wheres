// Gestes de la rédaction sur les sélections de l'Accueil. Les règles sont dans src/domain/selections.ts ; au journal, l'auteur est le compte connecté.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { confirmUrl, recentLogin, requireAdmin } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { villes } from '../../../domain/accueil';
import { dupliquerSelection, etat, lireSelection, retirerSelection, SelectionError } from '../../../domain/selections';
import { envoyer, type Envoi } from '../../../domain/selections-gestion';
import { clock } from '../../../lib/comme-dhab';
import { FLASH, SELECTIONS_PATH, type Flash } from '../../../lib/gestion';
import { enAdresse } from '../../../lib/gestion-selections';
import { memberError, wantsJson } from '../../../lib/member-json';

/** POST : action (save, publish, withdraw, duplicate), id (absent pour une nouvelle), ville, lu (état lu, en millisecondes) ;
 *  theme, titre, intro, epingle[], ecarte[], avant ; quand (maintenant, date), debut-* et fin-* (j, m, a, heure, fois).
 *  JSON : { message, id }, ou { error } 403 (connexion de plus de 24 h) et 422, avec `conflit` ou `fautes` s'il s'agit des dates. */
export const POST: APIRoute = async (ctx) => {
  const { id: actor } = requireAdmin(ctx);
  const form = await ctx.request.formData().catch(() => null), get = (k: string) => String(form?.get(k) ?? '').trim();
  const id = get('id') || null, action = get('action'), json = wantsJson(ctx.request);
  if (!form || (id && !/^\w{1,40}$/.test(id))) return new Response('Formulaire invalide', { status: 400 });
  // La page d'où l'on vient, avec ce qui était tapé : ni un refus ni une reconnexion ne le perdent.
  const page = (sel: string | null | undefined, contenu: boolean) => {
    const q = action === 'save' || action === 'publish' ? enAdresse(form, contenu) : new URLSearchParams();
    if (!sel && get('ville')) q.set('ville', get('ville'));
    return `${SELECTIONS_PATH}${sel ?? 'nouvelle'}/${q.size ? `?${q}` : ''}`;
  };
  if (!recentLogin(ctx.locals)) return json ? memberError(403, 'confirmer', { message: 'Ta connexion date de plus de 24 h. Reconnecte-toi avant de décider.' }) : ctx.redirect(confirmUrl(page(id, true)), 303);

  const db = getDb(env), now = clock(ctx.cookies), s = id ? await lireSelection(db, id) : null;
  if (id && !s) return json ? memberError(404, 'not_found') : new Response(null, { status: 404 });
  const run = async (): Promise<Envoi> => {
    if (s && get('ville') && get('ville') !== s.citySlug) throw new SelectionError(`Cette sélection appartient à ${s.cityName}. Une sélection ne change pas de ville.`);
    if (action === 'save' || action === 'publish') {
      const ville = (await villes(db)).find((v) => (s ? v.id === s.row.cityId : v.slug === get('ville')));
      if (!ville) throw new SelectionError('Cette ville n’est pas publiée.');
      return envoyer(db, actor, ville, s?.row ?? null, form, action === 'publish', now);
    }
    if (!s) throw new SelectionError('Action inconnue.');
    if (action === 'duplicate') return { ok: true, id: await dupliquerSelection(db, actor, s.row, now), text: 'Copie créée. C’est un brouillon, sans dates.' };
    if (action !== 'withdraw') throw new SelectionError('Action inconnue.');
    const planned = etat(s.row, now) === 'planned';
    await retirerSelection(db, actor, s.row, now);
    return { ok: true, id: s.row.id, text: planned ? 'Programmation annulée. L’Accueil garde son choix automatique.' : `Retirée. L’Accueil de ${s.cityName} revient au choix automatique.` };
  };
  const out = await run().catch((e): Envoi => { if (e instanceof SelectionError) return { ok: false, id: id ?? undefined, text: e.message }; throw e; });
  if (json) return out.ok ? Response.json({ message: out.text, id: out.id }) : memberError(422, out.text, { id: out.id, conflit: out.conflit, fautes: out.fautes });
  ctx.cookies.set(FLASH, { ok: out.ok, text: out.text } satisfies Flash, { path: SELECTIONS_PATH, maxAge: 60, httpOnly: true, secure: true, sameSite: 'lax' });
  return ctx.redirect(out.ok ? `${SELECTIONS_PATH}${out.id}/` : page(out.id, !out.garde), 303);
};
