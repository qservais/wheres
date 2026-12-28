// GET /api/cities/{ville}.json : la page d'une ville pour l'app, avec ses tours de quartier et ses sélections. Les cafés eux-mêmes sont dans /api/cafes.json.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { frTypo, listCities } from '../../../domain/cafes';
import { factLine, loadCityPages } from '../../../lib/linking';
import { badgeArtSrc, stickerPng } from '../../../lib/stickers';
import { cityFaq, type Faq } from '../../../lib/themes';

export const GET: APIRoute = async ({ params }) => {
  const db = getDb(env), known = (await listCities(db)).find((c) => c.slug === params.city);
  const data = known && await loadCityPages(db, known.countrySlug, known.slug);
  if (!data || !data.cafes.length) return Response.json({ error: 'not_found' }, { status: 404 });
  const { city, cafes, pages, ctx, menus, facts } = data, base = `/fr/${city.countrySlug}/${city.slug}/`;
  const paras = (t: string | null) => (t ?? '').split(/\n{2,}/).filter(Boolean).map(frTypo);
  const faq = (list: Faq[]) => list.map((f) => ({ q: f.q, a: frTypo(f.a), links: (f.links ?? []).map((l) => ({ name: l.name, url: `${base}${l.path}` })) }));
  return Response.json({
    slug: city.slug, name: city.nameFr, countryName: city.countryName, url: base, cafeCount: cafes.length, intro: paras(city.introFr), method: paras(city.methodFr), faq: faq(cityFaq(ctx, cafes, pages, menus)),
    pages: pages.map((p) => {
      const sticker = p.kind === 'quartier' ? badgeArtSrc(`quartier:${city.slug}:${p.slug}`) : undefined;
      return {
        kind: p.kind, slug: p.slug, url: `${base}${p.path}`, label: p.label, title: p.h1, intro: frTypo(p.intro), tourMeters: p.tour === undefined ? null : Math.round(p.tour), sticker: sticker ? stickerPng(sticker) : null, faq: faq(p.faq),
        cafes: p.cafes.map(({ cafe, note, hours }) => ({ id: cafe.id, name: cafe.name, fact: frTypo(factLine({ ...cafe, editorialFr: facts.get(cafe.id)?.editorialFr ?? null })), note: note ? frTypo(note) : null, hours: hours ?? null })),
      };
    }),
  }, { headers: { 'cache-control': 'public, s-maxage=300' } });
};
