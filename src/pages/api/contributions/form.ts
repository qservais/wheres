import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { ATTRIBUTES, type Attribute, CAFE_KINDS, formCafe, hasAttribute } from '../../../domain/contributions';
import { ECLAIREURS } from '../../../lib/features';
import { MESSAGES, t } from '../../../lib/i18n';

/** Les mots du formulaire, tels que la page les affiche. Ceux du suivi, des stickers et de la question arrivent avec leurs propres lectures. */
const texts = Object.fromEntries(Object.entries(MESSAGES.fr).filter(([k]) => /^contrib\.(?!sticker|msg|status|q\.)/.test(k)).map(([k, v]) => [k.slice('contrib.'.length), v]));

/** GET (?cafe=id) : de quoi afficher le formulaire d'une proposition, à remplir même sans compte. Sans `cafe` : un nouveau café. 404 si la fiche n'est pas visible. */
export const GET: APIRoute = async ({ url }) => {
  const id = url.searchParams.get('cafe'), row = id && ECLAIREURS ? await formCafe(getDb(env), id) : null;
  if (!ECLAIREURS || (id && !row)) return Response.json({ error: 'not_found' }, { status: 404 });
  return Response.json({
    cafe: row ? { id: row.id, name: row.name, address: row.address, postalCode: row.postalCode, status: row.status, hours: row.hours } : null,
    kinds: row ? CAFE_KINDS.map((k) => ({ kind: k, label: t('fr', `contrib.kind.${k}`), detail: t('fr', `contrib.kind.${k}.d`) })) : [{ kind: 'new_place', label: t('fr', 'contrib.kind.new_place'), detail: null }],
    attributes: row ? (Object.keys(ATTRIBUTES) as Attribute[]).map((a) => ({ id: a, label: t('fr', `contrib.attr.${a}`), present: hasAttribute(row, a) })) : [],
    texts,
  }, { headers: { 'cache-control': 'public, s-maxage=300' } });
};
