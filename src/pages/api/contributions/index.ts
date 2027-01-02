import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { jourDuCafe } from '../../../domain/cafes';
import { ContributionError, isKind, readPayload, reencodeWith, submitContribution } from '../../../domain/contributions';
import { alertClosure } from '../../../domain/contribution-mails';
import { ECLAIREURS } from '../../../lib/features';
import { t, uiLang } from '../../../lib/i18n';
import { rateLimiter, tooMany } from '../../../lib/voter';

const limited = rateLimiter(10);
/** Une photo de 8 Mo et quelques champs : au-delà, on ne lit même pas la requête. */
const MAX_BODY = 9 * 1024 * 1024;

/**
 * POST multipart : type, cle, cafeId?, champs du sujet, photo?, autre=oui (nouveau café malgré les fiches ressemblantes). Membre connecté.
 * JSON : { id } (201, ou 200 si la proposition existait déjà), sinon { error, message, matches? }. Sans JS : retour sur /contribuer/.
 */
export const POST: APIRoute = async (ctx) => {
  if (!ECLAIREURS) return new Response(null, { status: 404 });
  const user = requireUser(ctx);
  if (limited(user.id)) return tooMany();
  if (Number(ctx.request.headers.get('content-length') ?? 0) > MAX_BODY) return new Response('Envoi trop lourd', { status: 413 });
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });
  const lang = uiLang(String(form.get('lang') ?? '')), json = ctx.request.headers.get('accept')?.includes('application/json');
  const cafeId = String(form.get('cafeId') ?? '') || null, type = form.get('type');
  const page = (q: Record<string, string>) => ctx.redirect(`/${lang}/contribuer/?${new URLSearchParams({ ...(cafeId ? { cafe: cafeId } : {}), type: String(type), ...q })}`, 303);
  try {
    if (!isKind(type)) throw new ContributionError(422, 'contrib.err.generic');
    const photo = form.get('photo');
    const db = getDb(env), res = await submitContribution(db, user.id,
      { cafeId, clientKey: String(form.get('cle') ?? ''), payload: readPayload(type, form, cafeId ? await jourDuCafe(db, cafeId) : undefined), photo: photo instanceof File && photo.size ? photo : null, distinct: form.get('autre') === 'oui' },
      { bucket: env.MEDIA, reencode: reencodeWith(env.IMAGES), lang });
    if (res.created && type === 'closure') await alertClosure(db, res.id);
    return json ? Response.json({ id: res.id }, { status: res.created ? 201 : 200 }) : page({ envoi: 'ok' });
  } catch (e) {
    if (!(e instanceof ContributionError)) throw e;
    if (json) return Response.json({ error: e.key, message: t(lang, e.key), matches: e.matches }, { status: e.status });
    const keep = Object.fromEntries((['nom', 'ville', 'adresse'] as const).map((k) => [k === 'nom' ? 'q' : k, String(form.get(k) ?? '').slice(0, 200)]).filter(([, v]) => v));
    return page({ ...(type === 'new_place' ? keep : {}), erreur: e.key });
  }
};
