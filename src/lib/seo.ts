// JSON-LD construit uniquement à partir de NOS données visibles. Jamais d'aggregateRating, de review ni de donnée Google.
const SITE = 'https://wheres.coffee';
const abs = (path: string) => new URL(path, SITE).href;
const PUBLISHER = { '@type': 'Organization', name: "Where's Coffee?", url: SITE, logo: abs('/brand/icon-512.png') };
const DAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/** Retire les clés null/undefined/chaînes vides/tableaux vides. */
function clean<T extends Record<string, unknown>>(o: T): T {
  return Object.fromEntries(Object.entries(o).filter(([, v]) => v != null && v !== '' && !(Array.isArray(v) && !v.length))) as T;
}

export function jsonLdWebSite() {
  return { '@context': 'https://schema.org', '@type': 'WebSite', name: "Where's Coffee?", url: abs('/'), inLanguage: 'fr', publisher: PUBLISHER };
}

export function jsonLdBreadcrumb(items: { name: string; path: string }[]) {
  return {
    '@context': 'https://schema.org', '@type': 'BreadcrumbList',
    itemListElement: items.map((it, i) => ({ '@type': 'ListItem', position: i + 1, name: it.name, item: abs(it.path) })),
  };
}

export function jsonLdArticle(guide: { title: string; description: string; path: string; author: string; published: Date; modified: Date; image?: string | null }) {
  return clean({
    '@context': 'https://schema.org', '@type': 'Article',
    headline: guide.title, description: guide.description, mainEntityOfPage: abs(guide.path), inLanguage: 'fr',
    author: { '@type': 'Organization', name: guide.author, url: SITE },
    publisher: PUBLISHER,
    datePublished: guide.published.toISOString(), dateModified: guide.modified.toISOString(),
    image: guide.image ? abs(guide.image) : null,
  });
}

export interface CafeLd {
  name: string; path: string; address: string; postalCode: string | null; cityName: string;
  lat: number; lon: number; website: string | null; phone: string | null; instagram: string | null; facebook: string | null;
  specialties: string[]; priceNote: string | null; editorialFr: string | null; status: string;
  hours: { weekday: number; opens: string; closes: string }[];
  image?: string | null;
  /** Maillage : quartier (facultatif) puis ville, et le guide de la ville dont la fiche fait partie. */
  quartier?: string | null;
  guide?: { title: string; path: string };
}

/** Liste ordonnée de liens (guide d'une ville, envie). */
export function jsonLdItemList(name: string, path: string, items: { name: string; path: string }[]) {
  return {
    '@context': 'https://schema.org', '@type': 'ItemList', name, url: abs(path), numberOfItems: items.length,
    itemListElement: items.map((it, i) => ({ '@type': 'ListItem', position: i + 1, name: it.name, url: abs(it.path) })),
  };
}

export function jsonLdCafe(c: CafeLd) {
  const city = c.guide ? { '@type': 'City', name: c.cityName, url: abs(c.guide.path) } : { '@type': 'City', name: c.cityName };
  return clean({
    '@context': 'https://schema.org', '@type': 'CafeOrCoffeeShop',
    name: c.name, url: abs(c.path), description: c.editorialFr,
    containedInPlace: c.quartier ? { '@type': 'Place', name: `${c.quartier}, ${c.cityName}`, containedInPlace: city } : city,
    // isPartOf vit sur la page (CreativeWork), pas sur le lieu : la fiche fait partie du guide de la ville.
    mainEntityOfPage: c.guide ? { '@type': 'WebPage', '@id': abs(c.path), isPartOf: { '@type': 'Article', name: c.guide.title, url: abs(c.guide.path) } } : null,
    address: clean({ '@type': 'PostalAddress', streetAddress: c.address, postalCode: c.postalCode, addressLocality: c.cityName, addressCountry: 'BE' }), // shortcut: seule la Belgique est publiée ; passer le code pays de la ville à l'ouverture d'un autre pays.
    geo: { '@type': 'GeoCoordinates', latitude: c.lat, longitude: c.lon },
    telephone: c.phone, priceRange: c.priceNote,
    sameAs: [c.website, c.instagram, c.facebook].filter(Boolean),
    servesCuisine: c.specialties,
    image: c.image ? abs(c.image) : null,
    openingHoursSpecification: c.hours.map((h) => ({ '@type': 'OpeningHoursSpecification', dayOfWeek: `https://schema.org/${DAYS[h.weekday]}`, opens: h.opens, closes: h.closes })),
    // Fermeture : on ne publie pas d'horaires trompeurs.
    ...(c.status === 'closed' ? { openingHoursSpecification: undefined } : {}),
  });
}
