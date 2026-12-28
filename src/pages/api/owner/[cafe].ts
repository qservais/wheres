import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { requireCafeManager } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { ClaimError, opsMail, type OwnerPatch, storeOwnerPhoto, submitOwnerEdit } from '../../../domain/claims';
import { sniffPhoto } from '../../../domain/collection';
import { ownerView } from '../../../domain/owner';
import { sendMail } from '../../../lib/email';
import { memberError, memberJson, wantsJson } from '../../../lib/member-json';
import { readDay, toTime } from '../../../lib/saisie';

const WEEK = [0, 1, 2, 3, 4, 5, 6];

/** La fiche à gérer, pour l'app. Invité : { signedIn: false } ; sans droit sur ce café : 403. */
export const GET: APIRoute = async (ctx) => {
  const cafeId = ctx.params.cafe ?? '';
  if (ctx.locals.user) await requireCafeManager(ctx, cafeId);
  const view = ctx.locals.user && await ownerView(getDb(env), cafeId);
  return ctx.locals.user && !view ? memberError(404, 'not_found') : memberJson(ctx.locals.user, async () => view!);
};

/** POST multipart, champ `section` = infos | hours | exception | photo. Le droit est vérifié avant toute lecture du formulaire. `vu`, facultatif (infos, hours) : la valeur `seen` lue ; si la fiche a changé depuis, 409 et rien n'est écrit. JSON : { pending } (vrai : à vérifier avant publication) ou { error }. */
export const POST: APIRoute = async (ctx) => {
  const cafeId = ctx.params.cafe ?? '';
  const user = await requireCafeManager(ctx, cafeId);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });
  const str = (k: string) => (form.has(k) ? String(form.get(k) ?? '') : undefined);
  const section = str('section');
  const back = (q: string) => ctx.redirect(`/fr/proprietaire/${cafeId}/?${q}#${section}`, 303);

  const patch: OwnerPatch = { seen: str('vu') };
  let key: string | null = null;
  try {
    if (section === 'infos') {
      Object.assign(patch, { name: str('name'), address: str('address'), website: str('website'), phone: str('phone'), instagram: str('instagram'), facebook: str('facebook') });
    } else if (section === 'hours') {
      patch.hours = WEEK.filter((d) => !form.get(`closed-${d}`)).flatMap((d) => [`${d}`, `${d}-2`].filter((k) => str(`opens-${k}`)).map((k) => ({ weekday: d, opens: toTime(str(`opens-${k}`)!), closes: toTime(str(`closes-${k}`) ?? '') })));
    } else if (section === 'exception') {
      patch.exception = { date: readDay(form, 'date'), closed: form.get('closed') === 'on', opens: toTime(str('opens') ?? '') || null, closes: toTime(str('closes') ?? '') || null, note: str('note') };
    } else if (section === 'photo') {
      if (form.get('rights') !== 'on') throw new ClaimError(422, 'Confirme que tu as les droits sur cette photo.');
      const file = form.get('photo');
      const type = file instanceof File ? await sniffPhoto(file) : null;
      // HEIC exclu : publiée telle quelle, elle ne s'afficherait pas dans la plupart des navigateurs.
      if (!type || type === 'image/heic') throw new ClaimError(422, 'Photo refusée : 8 Mo maximum, JPEG, PNG ou WebP.');
      key = await storeOwnerPhoto(env.MEDIA, cafeId, file as File, type);
      patch.photo = { r2Key: key, credit: str('credit') ?? '' };
    } else {
      return new Response('Section inconnue', { status: 400 });
    }
    const reqs = await submitOwnerEdit(getDb(env), user.id, cafeId, patch);
    if (reqs.length) {
      await sendMail(opsMail(`Modification ${cafeId}`, [
        `Modification de fiche par ${user.email} (café ${cafeId})`,
        ...reqs.map((r) => `- ${r.field} [${r.status}] ${r.id} : ${r.oldValue ?? '∅'} → ${r.newValue ?? '∅'}`),
      ])).catch((e) => console.error('[owner] notification', e));
    }
    const pending = reqs.some((r) => r.status === 'pending');
    return wantsJson(ctx.request) ? Response.json({ pending }) : back(pending ? 'ok=attente' : 'ok=1');
  } catch (e) {
    if (key) await env.MEDIA.delete(key);
    if (e instanceof ClaimError) return wantsJson(ctx.request) ? memberError(e.status, e.message) : back(`erreur=${encodeURIComponent(e.message)}`);
    throw e;
  }
};
