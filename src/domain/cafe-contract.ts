// Contrat public du détail d'un café, lu par les apps natives (docs/api-mobile.md). Fonction pure : la route lit la base et l'appelle.
// Rien de privé ne sort d'ici : ni membre, ni source interne, ni identifiant Google. On ajoute des champs ; en retirer ou en renommer un demande `v: 2`.
import { FIXED_OPEN, isOpen, statusAt, statusParts } from '../lib/open-status';
import { menuPriced, splitSection } from '../lib/menu';
import { attrLabel } from '../lib/explore-filters';
import { splitCafeName } from '../lib/names';
import { partnerStickerOf, stickerPng, stickerSrc } from '../lib/stickers';
import { frTypo, packTimes, photoUrl, served, type CafeDetail } from './cafes';

export const CONTRACT_VERSION = 1;
export type OpenState = 'open' | 'closed' | 'unsure' | 'temp_closed' | 'closed_for_good';

/** La ligne de disponibilité de la fiche web (OpenRow), mot pour mot. « Ferme dans 12 min » reste `open`. */
export function openLine(cafe: Pick<CafeDetail, 'status' | 'hours' | 'exceptions'>, now: Date): { state: OpenState; lead: string; rest: string | null } {
  if (cafe.status === 'temp_closed' || cafe.status === 'closed') {
    const { lead, rest } = FIXED_OPEN[cafe.status];
    return { state: cafe.status === 'closed' ? 'closed_for_good' : 'temp_closed', lead, rest };
  }
  const s = statusAt(packTimes(cafe), now), [lead, rest] = statusParts(s);
  return { state: isOpen(s) ? 'open' : (s.state as 'closed' | 'unsure'), lead, rest: rest || null };
}

export function cafeContract(cafe: CafeDetail, { now, site }: { now: Date; site: URL | string }) {
  const display = splitCafeName(cafe.name), sticker = partnerStickerOf(cafe.id);
  return {
    v: CONTRACT_VERSION, generatedAt: now.toISOString(), timezone: 'Europe/Brussels',
    cafe: {
      id: cafe.id, slug: cafe.slug, name: cafe.name, shortName: display.main, branch: display.branch,
      address: cafe.address, postalCode: cafe.postalCode, cityName: cafe.cityName, citySlug: cafe.citySlug, countrySlug: cafe.countrySlug,
      quartier: cafe.quartier, lat: cafe.lat, lon: cafe.lon,
      status: cafe.status as 'published' | 'temp_closed' | 'closed', toConfirm: cafe.toConfirm,
      tags: cafe.tags.map((tag) => ({ tag, label: attrLabel(tag) })), // le libellé d'AttrChip : « Chiens admis »
      specialties: served(cafe.specialties).map(frTypo),
      description: cafe.editorialFr ? frTypo(cafe.editorialFr) : null, priceNote: cafe.priceNote,
      photos: cafe.photos.map((p) => ({ url: photoUrl(p), thumb: photoUrl(p, 320), large: photoUrl(p, 1080), author: p.author, platform: p.platform })),
      // PNG : ni SwiftUI ni Compose ne dessinent un SVG sans bibliothèque. Le dessin est celui de la fiche.
      sticker: sticker ? { url: stickerPng(stickerSrc(sticker)) } : null,
      hours: cafe.hours.map(({ weekday, opens, closes }) => ({ weekday, opens, closes })),
      hoursVerifiedAt: cafe.hoursVerifiedAt?.toISOString() ?? null,
      exceptions: cafe.exceptions.map(({ date, closed, opens, closes, note }) => ({ date, closed, opens, closes, note })),
      open: openLine(cafe, now),
      menu: cafe.menu ? {
        priced: menuPriced(cafe.menu), delivery: cafe.menu.source_type === 'livraison', // « Prix en livraison. »
        sections: cafe.menu.sections.map((s) => { const { name, detail } = splitSection(s.name); return { name, detail: detail ?? null, items: s.items.map((i) => ({ name: i.name, price: i.price, note: i.note ?? null })) }; }),
      } : null,
      links: { website: cafe.website, instagram: cafe.instagram, facebook: cafe.facebook, phone: cafe.phone },
      url: new URL(`/fr/${cafe.countrySlug}/${cafe.citySlug}/${cafe.slug}/`, site).href,
    },
  };
}
export type CafeContract = ReturnType<typeof cafeContract>;
