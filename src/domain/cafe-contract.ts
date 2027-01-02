// Contrat public du détail d'un café, lu par les apps natives (docs/api-mobile.md). Fonction pure : la route lit la base et l'appelle.
// Rien de privé ne sort d'ici : ni membre, ni source interne, ni identifiant Google. On ajoute des champs ; en retirer ou en renommer un demande `v: 2`.
import { FIXED_OPEN, isOpen, statusAt, statusParts } from '../lib/open-status';
import { addressLabel, splitCafeName } from '../lib/names';
import { cafeLinks } from '../lib/linking';
import { tight } from '../lib/hours';
import { menuPriced, splitSection } from '../lib/menu';
import { attrLabel } from '../lib/explore-filters';
import { partnerStickerOf, stickerPng, stickerSrc } from '../lib/stickers';
import { BADGE_LABEL } from './cafe-badges';
import { addressesOf, type CafeGroup } from './cafe-groups';
import { frTypo, packTimes, photoUrl, publicSource, served, tagLabel, type CafeDetail, type CafeSummary } from './cafes';
import type { cafeRegulars } from './leaderboard';
import { reviewTagLabel, type listReviews, type tagCounts } from './reviews';

export const CONTRACT_VERSION = 1;
export type OpenState = 'open' | 'closed' | 'unsure' | 'temp_closed' | 'closed_for_good';

/** La ligne de disponibilité de la fiche web (OpenRow), mot pour mot. « Ferme dans 12 min » reste `open`. */
export function openLine(cafe: Pick<CafeDetail, 'status' | 'hours' | 'exceptions' | 'timezone' | 'countrySlug'>, now: Date): { state: OpenState; lead: string; rest: string | null } {
  if (cafe.status === 'temp_closed' || cafe.status === 'closed') {
    const { lead, rest } = FIXED_OPEN[cafe.status];
    return { state: cafe.status === 'closed' ? 'closed_for_good' : 'temp_closed', lead, rest };
  }
  const s = statusAt(packTimes(cafe, cafe), now), [lead, rest] = statusParts(s);
  return { state: isOpen(s) ? 'open' : (s.state as 'closed' | 'unsure'), lead, rest: rest || null };
}

type CityCafe = Pick<CafeSummary, 'id' | 'slug' | 'name' | 'address' | 'citySlug' | 'countrySlug' | 'lat' | 'lon' | 'tags'>;
/** Ce que la fiche web montre à un invité autour du café : habitués, avis publiés, cafés de la ville. Lu sans membre courant, donc le même pour tous. */
export interface Around { regulars: Pick<Awaited<ReturnType<typeof cafeRegulars>>, 'crown' | 'rows'>; reviews: Awaited<ReturnType<typeof listReviews>>; reviewTags: Awaited<ReturnType<typeof tagCounts>>; city: CityCafe[]; groups: Map<string, CafeGroup> }

/** Profil d'un membre, seulement s'il l'a rendu public. */
const member = (handle: string, open: boolean, site: URL | string) => ({ handle, url: open ? new URL(`/fr/membres/${handle}/`, site).href : null });
const near = (c: CityCafe) => ({ id: c.id, slug: c.slug, name: c.name, citySlug: c.citySlug, countrySlug: c.countrySlug });

export function cafeContract(cafe: CafeDetail, { now, site, around }: { now: Date; site: URL | string; around: Around }) {
  const display = splitCafeName(cafe.name), sticker = partnerStickerOf(cafe.id);
  const links = cafeLinks(cafe, around.city), hoursUrl = cafe.hoursSource && publicSource(cafe.hoursSource.url), { crown } = around.regulars;
  return {
    v: CONTRACT_VERSION, generatedAt: now.toISOString(), timezone: cafe.timezone,
    cafe: {
      id: cafe.id, slug: cafe.slug, name: cafe.name, shortName: display.main, branch: display.branch,
      address: cafe.address, postalCode: cafe.postalCode, cityName: cafe.cityName, citySlug: cafe.citySlug, countrySlug: cafe.countrySlug, timezone: cafe.timezone,
      quartier: cafe.quartier, lat: cafe.lat, lon: cafe.lon,
      status: cafe.status as 'published' | 'temp_closed' | 'closed', toConfirm: cafe.toConfirm,
      tags: cafe.tags.map((tag) => ({ tag, label: attrLabel(tag) })), // le libellé d'AttrChip : « Chiens admis »
      specialties: served(cafe.specialties).map(frTypo),
      description: cafe.editorialFr ? frTypo(cafe.editorialFr) : null, priceNote: cafe.priceNote,
      photos: cafe.photos.map((p) => ({ url: photoUrl(p), thumb: photoUrl(p, 320), large: photoUrl(p, 1080), author: p.author, platform: p.platform, alt: p.alt, focal: p.focal ?? null })),
      // PNG : ni SwiftUI ni Compose ne dessinent un SVG sans bibliothèque. Le dessin est celui de la fiche.
      sticker: sticker ? { url: stickerPng(stickerSrc(sticker)) } : null,
      distinctions: (cafe.badges ?? []).map((kind) => ({ kind, label: BADGE_LABEL[kind] })),
      addresses: addressesOf<CityCafe>(cafe, around.city, around.groups).map((c) => ({ ...near(c), ...addressLabel(c), current: c.id === cafe.id })),
      hours: cafe.hours.map(({ weekday, opens, closes }) => ({ weekday, opens, closes })),
      hoursVerifiedAt: cafe.hoursVerifiedAt?.toISOString() ?? null,
      hoursSource: hoursUrl ? { url: hoursUrl } : null,
      exceptions: cafe.exceptions.map(({ date, closed, opens, closes, note, source }) => ({ date, closed, opens, closes, note, source })),
      open: openLine(cafe, now),
      menu: cafe.menu ? {
        priced: menuPriced(cafe.menu), delivery: cafe.menu.source_type === 'livraison', // « Prix en livraison. »
        sections: cafe.menu.sections.map((s) => { const { name, detail } = splitSection(s.name); return { name, detail: detail ?? null, items: s.items.map((i) => ({ name: i.name, price: i.price, note: i.note ? tight(i.note) : null })) }; }),
      } : null,
      links: { website: cafe.website, instagram: cafe.instagram, facebook: cafe.facebook, phone: cafe.phone },
      regulars: {
        crown: crown && { ...member(crown.handle, crown.public, site), days: crown.days },
        rows: around.regulars.rows.map((r) => ({ rank: r.rank, ...member(r.handle, r.public, site), days: r.days })),
      },
      reviews: {
        liked: around.reviewTags.slice(0, 6).map((t) => ({ tag: t.tag, label: reviewTagLabel(t.tag), count: t.count })),
        items: around.reviews.map((r) => ({
          id: r.id, author: r.author, url: r.handle && member(r.handle, true, site).url, body: r.body, createdAt: r.createdAt.toISOString(),
          tags: r.tags.map((tag) => ({ tag, label: reviewTagLabel(tag) })), reply: r.reply && r.reply.body,
        })),
      },
      nearby: links.nearby.map((x) => ({ ...near(x.cafe), meters: Math.round(x.meters) })),
      sameSpirit: links.spirit.map((x) => ({ ...near(x.cafe), common: tagLabel(x.envies[0].tag) })),
      url: new URL(`/fr/${cafe.countrySlug}/${cafe.citySlug}/${cafe.slug}/`, site).href,
    },
  };
}
export type CafeContract = ReturnType<typeof cafeContract>;
