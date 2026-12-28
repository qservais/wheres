import type { APIRoute } from 'astro';
import { TEXT_PAGES, textPage } from '../../../lib/text-page';

/** Méthode, confidentialité, conditions, mentions légales, en blocs. Le texte vient de la page elle-même, rendue ici. */
export const GET: APIRoute = async ({ params, rewrite }) => {
  const page = params.page ?? '';
  if (!Object.hasOwn(TEXT_PAGES, page)) return Response.json({ error: 'not_found' }, { status: 404 });
  const path = `/fr/${TEXT_PAGES[page as keyof typeof TEXT_PAGES]}/`, html = await rewrite(path);
  if (!html.ok) return Response.json({ error: 'indisponible' }, { status: 503, headers: { 'cache-control': 'no-store' } });
  return Response.json({ page, url: path, ...(await textPage(html)) }, { headers: { 'cache-control': 'public, s-maxage=300' } });
};
