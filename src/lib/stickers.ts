import { uiLang } from "./i18n";
import { STICKER_LABELS } from "./sticker-labels";
// Registre de la Sticker Library (48 SVG 512 × 512 dans public/brand/stickers/), généré depuis son manifest.json.
// `id` est la clé graphique stable. `integrationStatus` est une intention éditoriale, jamais une règle de déblocage :
// seules les correspondances de BADGE_STICKERS, vers des badges réels de src/domain/badges.ts, sont actives.
// `?v=` dans `file` : à augmenter quand un dessin est remplacé (cache d'une journée, public/_headers).
// Les stickers de la boutique (prix dans src/domain/shop.ts, STICKER_PRICES) s'échangent contre des woffees.
export const STICKERS = [
  { id: "first-sip", name: "First Sip", file: "stickers/01-first-sip.svg", series: "A — Passeport & Liège", category: "milestone", integrationStatus: "once_first_confirmed" },
  { id: "bronze-5", name: "5 Cafés · Bronze", file: "stickers/02-bronze-5.svg", series: "A — Passeport & Liège", category: "milestone", integrationStatus: "threshold_candidate_5" },
  { id: "silver-10", name: "10 Cafés · Argent", file: "stickers/03-silver-10.svg", series: "A — Passeport & Liège", category: "milestone", integrationStatus: "threshold_candidate_10" },
  { id: "half-city", name: "La moitié de Liège", file: "stickers/04-half-city.svg", series: "A — Passeport & Liège", category: "milestone", integrationStatus: "city_half_candidate" },
  { id: "local-legend", name: "Local Legend", file: "stickers/05-local-legend.svg", series: "A — Passeport & Liège", category: "district", integrationStatus: "candidate" },
  { id: "city-complete-liege", name: "Liège 100 %", file: "stickers/06-city-complete-liege.svg", series: "A — Passeport & Liège", category: "milestone", integrationStatus: "city_complete_candidate" },
  { id: "outremeuse", name: "Outremeuse", file: "stickers/07-outremeuse.svg?v=2", series: "A — Passeport & Liège", category: "district", integrationStatus: "district_candidate" },
  { id: "hors-chateau", name: "Hors-Château", file: "stickers/08-hors-chateau.svg?v=2", series: "A — Passeport & Liège", category: "district", integrationStatus: "district_candidate" },
  { id: "centre-liege", name: "Le Carré", file: "stickers/09-centre-liege.svg?v=2", series: "A — Passeport & Liège", category: "district", integrationStatus: "district_candidate" },
  { id: "coffee-traveller", name: "Coffee Traveller", file: "stickers/10-coffee-traveller.svg", series: "A — Passeport & Liège", category: "travel", integrationStatus: "candidate" },
  { id: "explorer-50", name: "50 Cafés · Explorer", file: "stickers/11-explorer-50.svg", series: "A — Passeport & Liège", category: "milestone", integrationStatus: "threshold_candidate_50" },
  { id: "tamponne", name: "Tamponné !", file: "stickers/12-tamponne.svg", series: "A — Passeport & Liège", category: "milestone", integrationStatus: "confirmed_visit_candidate" },
  { id: "brand", name: "Where’s Coffee?", file: "stickers/13-brand.svg", series: "B — Coffee lifestyle", category: "brand", integrationStatus: "decorative" },
  { id: "cafe-dabord", name: "Café d’abord", file: "stickers/14-cafe-dabord.svg", series: "B — Coffee lifestyle", category: "lifestyle", integrationStatus: "decorative" },
  { id: "jy-retourne", name: "J’y retourne !", file: "stickers/15-jy-retourne.svg", series: "B — Coffee lifestyle", category: "lifestyle", integrationStatus: "candidate" },
  { id: "moka", name: "Moka", file: "stickers/16-moka.svg", series: "B — Coffee lifestyle", category: "methods", integrationStatus: "candidate" },
  { id: "bons-filtres", name: "Bon pour les filtres", file: "stickers/17-bons-filtres.svg", series: "B — Coffee lifestyle", category: "methods", integrationStatus: "candidate" },
  { id: "matcha-club", name: "Matcha Club", file: "stickers/18-matcha-club.svg", series: "B — Coffee lifestyle", category: "methods", integrationStatus: "candidate" },
  { id: "brunch", name: "Brunch ?", file: "stickers/19-brunch.svg", series: "B — Coffee lifestyle", category: "lifestyle", integrationStatus: "candidate" },
  { id: "lait-avoine", name: "Lait d’avoine", file: "stickers/20-lait-avoine.svg", series: "B — Coffee lifestyle", category: "lifestyle", integrationStatus: "decorative" },
  { id: "pause-cafe", name: "Pause café", file: "stickers/21-pause-cafe.svg", series: "B — Coffee lifestyle", category: "lifestyle", integrationStatus: "decorative" },
  { id: "pepites", name: "Pépites", file: "stickers/22-pepites.svg", series: "B — Coffee lifestyle", category: "lifestyle", integrationStatus: "candidate" },
  { id: "torrefie", name: "Torréfié sur place", file: "stickers/23-torrefie.svg", series: "B — Coffee lifestyle", category: "methods", integrationStatus: "candidate" },
  { id: "one-more", name: "One More Coffee?", file: "stickers/24-one-more.svg", series: "B — Coffee lifestyle", category: "lifestyle", integrationStatus: "decorative" },
  { id: "explorer-100", name: "100 Cafés · Explorer", file: "stickers/25-explorer-100.svg", series: "C — Explorer & voyages", category: "milestone", integrationStatus: "threshold_candidate_100" },
  { id: "three-cities", name: "3 villes · Coffee Traveller", file: "stickers/26-three-cities.svg", series: "C — Explorer & voyages", category: "travel", integrationStatus: "candidate" },
  { id: "new-city", name: "Nouvelle ville", file: "stickers/27-new-city.svg", series: "C — Explorer & voyages", category: "travel", integrationStatus: "candidate" },
  { id: "weekend-cafe", name: "Weekend café", file: "stickers/28-weekend-cafe.svg", series: "C — Explorer & voyages", category: "habits", integrationStatus: "candidate" },
  { id: "cafes-matin", name: "Cafés du matin", file: "stickers/29-cafes-matin.svg", series: "C — Explorer & voyages", category: "habits", integrationStatus: "candidate" },
  { id: "hors-sentiers", name: "Hors des sentiers", file: "stickers/30-hors-sentiers.svg", series: "C — Explorer & voyages", category: "travel", integrationStatus: "candidate" },
  { id: "tour-liege", name: "Tour de Liège", file: "stickers/31-tour-liege.svg", series: "C — Explorer & voyages", category: "district", integrationStatus: "candidate" },
  { id: "belgium-club", name: "Belgium Coffee Club", file: "stickers/32-belgium-club.svg", series: "C — Explorer & voyages", category: "travel", integrationStatus: "decorative" },
  { id: "cafe-velo", name: "Café à vélo", file: "stickers/33-cafe-velo.svg", series: "C — Explorer & voyages", category: "habits", integrationStatus: "decorative" },
  { id: "random-cafe", name: "Un café au hasard", file: "stickers/34-random-cafe.svg", series: "C — Explorer & voyages", category: "travel", integrationStatus: "candidate" },
  { id: "carnet-complet", name: "Carnet complet", file: "stickers/35-carnet-complet.svg", series: "C — Explorer & voyages", category: "milestone", integrationStatus: "city_complete_candidate" },
  { id: "premier-tampon", name: "Premier tampon", file: "stickers/36-premier-tampon.svg", series: "C — Explorer & voyages", category: "milestone", integrationStatus: "once_first_confirmed" },
  { id: "espresso-club", name: "Espresso Club", file: "stickers/37-espresso-club.svg", series: "D — Culture café", category: "methods", integrationStatus: "candidate" },
  { id: "flat-white", name: "Flat White", file: "stickers/38-flat-white.svg", series: "D — Culture café", category: "methods", integrationStatus: "candidate" },
  { id: "cold-brew", name: "Cold Brew", file: "stickers/39-cold-brew.svg", series: "D — Culture café", category: "methods", integrationStatus: "candidate" },
  { id: "double-shot", name: "Double Shot", file: "stickers/40-double-shot.svg", series: "D — Culture café", category: "methods", integrationStatus: "decorative" },
  { id: "pas-de-deca", name: "Pas de déca", file: "stickers/41-pas-de-deca.svg", series: "D — Culture café", category: "lifestyle", integrationStatus: "decorative" },
  { id: "decaf-club", name: "Decaf Club", file: "stickers/42-decaf-club.svg", series: "D — Culture café", category: "lifestyle", integrationStatus: "decorative" },
  { id: "grand-bonheur", name: "Petit café grand bonheur", file: "stickers/43-grand-bonheur.svg", series: "D — Culture café", category: "lifestyle", integrationStatus: "decorative" },
  { id: "coffee-date", name: "Coffee Date?", file: "stickers/44-coffee-date.svg", series: "D — Culture café", category: "lifestyle", integrationStatus: "decorative" },
  { id: "cafe-prefere", name: "Mon café préféré", file: "stickers/45-cafe-prefere.svg", series: "D — Culture café", category: "lifestyle", integrationStatus: "decorative" },
  { id: "specialite", name: "Café de spécialité", file: "stickers/46-specialite.svg", series: "D — Culture café", category: "methods", integrationStatus: "candidate" },
  { id: "pour-over", name: "Pour Over", file: "stickers/47-pour-over.svg", series: "D — Culture café", category: "methods", integrationStatus: "candidate" },
  { id: "bonjour-cafe", name: "Bonjour café", file: "stickers/48-bonjour-cafe.svg", series: "D — Culture café", category: "lifestyle", integrationStatus: "decorative" },
] as const;

export type StickerId = (typeof STICKERS)[number]['id'];
export type StickerEntry = (typeof STICKERS)[number];

const BY_ID = new Map<string, StickerEntry>(STICKERS.map((s) => [s.id, s]));
export const stickerById = (id: StickerId): StickerEntry => BY_ID.get(id)!;
export const stickerSrc = (s: { file: string }) => `/brand/${s.file}`;
/** Le même dessin en PNG 408 × 408, pour l'iPhone (widget, iMessage), qui ne lit pas le SVG. Fichiers : scripts/brand-png.mjs. */
export const stickerPng = (src: string) => src.replace('/stickers/', '/stickers/png/').replace(/\.svg(\?.*)?$/, '.png');

/**
 * Stickers « Partenaires » : un seul SVG par établissement (clé : `cafes.id`), le même sur l'offre, le bon et la planche.
 * Nouveau partenaire : déposer son SVG dans public/brand/stickers/partenaires/ et ajouter une ligne ici. Sans ligne, une offre ne promet aucun sticker.
 * Un sticker acquis est écrit dans `sticker_purchases` sous son `id`, qui ne change donc jamais. Le nom propre ne se traduit pas.
 */
export const PARTNER_STICKERS = [
  { id: 'partenaire-yosh-club', cafeId: '01MA9N5CG03G2W672KD7WAGJPV', name: 'Yosh Club', file: 'stickers/partenaires/sticker-yoshclub.svg' },
] as const;
export type PartnerSticker = { id: string; cafeId: string; name: string; file: string };
export const partnerStickerOf = (cafeId: string): PartnerSticker | undefined => PARTNER_STICKERS.find((s) => s.cafeId === cafeId);
/**
 * Visuel d'une couronne sur le profil : le sticker officiel du café tant que son offre partenaire est active, sinon la tasse couronnée.
 * Décoratif : ne dit rien des achats du membre et n'entre pas dans la collection.
 */
export const crownVisual = (cafeId: string, activeOfferCafes: ReadonlySet<string>) => {
  const s = activeOfferCafes.has(cafeId) ? partnerStickerOf(cafeId) : undefined;
  return s ? { src: `/brand/${s.file}`, size: 60 } : { src: '/brand/ornaments/tasse-couronnee.svg', size: 44 };
};
export const isPartnerSticker = (id: string) => PARTNER_STICKERS.some((s) => s.id === id);

/**
 * Série du mois de la boutique, « Mauvaises habitudes » (lot 01, 27/12/2026) : hors des 48 du registre, sans déclinaison par langue.
 * Prix et prérequis : src/domain/shop.ts. Le lot 02 reste dans brand/originaux/, sans ligne ici : il ne peut ni s'afficher ni s'acheter.
 * Un sticker acquis garde son `id` et son dessin, même si la vente s'arrête.
 */
export const PREMIUM_STICKERS = [
  { id: 'premium-solo', name: 'Solo', file: 'stickers/premium/premium-solo.svg', line: 'Un seul. Pour commencer.' },
  { id: 'premium-doppio', name: 'Doppio', file: 'stickers/premium/premium-doppio.svg', line: 'J’avais dit un seul café. Pas un seul shot.' },
  { id: 'premium-turbo', name: 'Turbo', file: 'stickers/premium/premium-turbo.svg', line: 'J’entends les couleurs.' },
  { id: 'premium-terrasse', name: 'En terrasse', file: 'stickers/premium/premium-terrasse.svg', line: 'Même quand il fait 8 degrés.' },
  { id: 'premium-oat-couture', name: 'Oat Couture', file: 'stickers/premium/premium-oat-couture.svg', line: 'Le supplément avoine, c’est du luxe.' },
  { id: 'premium-ardoise', name: 'Sur mon ardoise', file: 'stickers/premium/premium-ardoise.svg', line: 'Tu me connais, je passe demain.' },
  { id: 'premium-moka-retro', name: 'Moka rétro', file: 'stickers/premium/premium-moka-retro.svg', line: 'À l’italienne, évidemment.' },
  { id: 'premium-hors-service', name: 'Hors service', file: 'stickers/premium/premium-hors-service.svg', line: 'Merci de revenir après mon café.' },
  { id: 'premium-decaf', name: 'Décaf', file: 'stickers/premium/premium-decaf.svg', line: 'Personne n’est obligé de le savoir.' },
  { id: 'premium-ca-moud', name: 'Ça moud', file: 'stickers/premium/premium-ca-moud.svg', line: 'Doucement mais sûrement.' },
  { id: 'premium-derniere', name: 'La dernière', file: 'stickers/premium/premium-derniere.svg', line: 'C’est ce que tu disais au précédent.' },
  { id: 'premium-chevaliere', name: 'La chevalière 999', file: 'stickers/premium/premium-chevaliere.svg', line: 'Aucun avantage. Aucune réduction. Absolument rien. Mais regarde cette bague.' },
] as const;
export type PremiumStickerId = (typeof PREMIUM_STICKERS)[number]['id'];

/** Sticker acquis hors badges (`sticker_purchases`), prêt pour StickerPick : boutique ou partenaire. undefined si l'id n'existe plus. */
export function ownedSticker(id: string) {
  const partner: PartnerSticker | undefined = PARTNER_STICKERS.find((s) => s.id === id);
  const premium = PREMIUM_STICKERS.find((s) => s.id === id);
  const art = partner ?? premium ?? BY_ID.get(id);
  if (!art) return undefined;
  const description = partner ? 'Sticker exclusif de ce café partenaire. Il reste dans ta collection.' : premium?.line ?? 'Échangé contre des woffees à la boutique.';
  // Le dessin d'un partenaire est déjà posé de travers : pas de rotation de plus.
  return { id: `boutique:${id}`, info: { name: art.name, description, family: 'boutique' as const }, art, tilt: partner ? 0 : undefined };
}

/**
 * Badge réel → sticker. Les visuels de Liège ne servent qu'aux badges de Liège (ids exacts, vérifiés en D1 locale) ;
 * toute autre ville, tout autre quartier ou thème garde le rendu de repli de Sticker.astro.
 */
export const BADGE_STICKERS: Record<string, StickerId> = {
  'first-sip': 'first-sip',
  'coffee-traveller': 'coffee-traveller',
  'hidden-gems': 'pepites',
  'espresso-explorer': 'explorer-50',
  'bronze:liege': 'bronze-5',
  'argent:liege': 'silver-10',
  'or:liege': 'half-city',
  'local-legend:liege': 'local-legend',
  'quartier:liege:outremeuse': 'outremeuse',
  'quartier:liege:hors-chateau-marche': 'hors-chateau',
  'quartier:liege:centre-carre': 'centre-liege',
  'theme:liege:torrefaction': 'torrefie',
  'theme:liege:brunch': 'brunch',
  'theme:liege:matcha': 'matcha-club',
  'theme:liege:filtre': 'bons-filtres',
  'carnet-complet:liege': 'carnet-complet',
  // Règles v3 : bienvenue, habitudes, voyage, avis.
  'bonjour-cafe': 'bonjour-cafe',
  'premier-tampon': 'premier-tampon',
  'jy-retourne': 'jy-retourne',
  'cafe-prefere': 'cafe-prefere',
  'new-city': 'new-city',
  'three-cities': 'three-cities',
  'explorer-100': 'explorer-100',
  'tour-liege': 'tour-liege',
  'hors-sentiers': 'hors-sentiers',
  'weekend-cafe': 'weekend-cafe',
  specialite: 'specialite',
  'grand-bonheur': 'grand-bonheur',
  'one-more': 'one-more',
};

/** Moment de confirmation (« Tamponné ! » après une visite confirmée), jamais un badge. */
export const CONFIRMED_VISIT_STICKER: StickerId = 'tamponne';

/** Pas encore activés : aucune règle, aucun prix. belgium-club attend 3 villes belges ; cafes-matin exigerait l'heure de visite (non stockée). */
export const SOON_STICKERS: readonly StickerId[] = ['belgium-club', 'cafes-matin'];

/** Écran « ville complétée » (CityComplete), par slug de ville. */
export const CITY_COMPLETE_STICKERS: Record<string, StickerId> = { liege: 'city-complete-liege' };

export const stickerForBadge = (badgeId: string): StickerEntry | undefined => {
  const id = BADGE_STICKERS[badgeId];
  return id ? stickerById(id) : undefined;
};

/**
 * Quartiers de Liège sans sticker de la Library (kit V8, même famille graphique ; ids exacts des badges, vérifiés en D1).
 * Visuel seul, hors des 48 stickers du registre. Un dessin par quartier, jamais partagé.
 * `?v=` : à augmenter quand un dessin est remplacé, sinon les téléphones gardent l'ancien une journée (public/_headers).
 */
export const DISTRICT_ART: Record<string, string> = {
  'quartier:liege:saint-jacques-avroy': '/brand/stickers/quartiers/saint-jacques-avroy.svg?v=4',
  'quartier:liege:saint-paul-cathedrale': '/brand/stickers/quartiers/saint-paul-cathedrale.svg?v=4',
  'quartier:liege:centre': '/brand/stickers/quartiers/centre.svg',
  'quartier:liege:guillemins': '/brand/stickers/quartiers/guillemins.svg?v=2',
  'quartier:liege:belle-ile': '/brand/stickers/quartiers/belle-ile.svg',
  'quartier:liege:longdoz-mediacite': '/brand/stickers/quartiers/longdoz-mediacite.svg',
};
/** Stickers de règle dessinés après le registre des 48 : visuel seul, comme les quartiers (pas de déclinaison par langue). */
export const RULE_ART: Record<string, string> = { rebonjour: '/brand/stickers/49-rebonjour.svg' };
/** Les Éclaireurs du café : huit dessins du kit, montrés tels quels (ids : ECLAIREUR_STICKERS, src/domain/contributions.ts). */
const ECLAIREUR_ART = new Set(['coup-de-pouce', 'oeil-de-lynx', 'a-la-bonne-heure', 'denicheur-de-pepites', 'paparazzi', 'guide-du-coin', 'eclaireur', 'la-redaction']);
/** Visuel d'un badge : sticker de la Library, sinon dessin de quartier ; undefined = rendu de repli (Sticker.astro). */
export const badgeArtSrc = (badgeId: string): string | undefined => {
  const s = stickerForBadge(badgeId);
  return s ? stickerSrc(s) : DISTRICT_ART[badgeId] ?? RULE_ART[badgeId] ?? (ECLAIREUR_ART.has(badgeId) ? `/brand/stickers/eclaireurs/${badgeId}.svg` : undefined);
};

/**
 * Visuel d'un sticker selon la langue : FR = original (public/brand/stickers/), nl/en/es = déclinaison internationale V7
 * (public/brand/stickers/intl/, même nom de fichier). L'id ne change jamais avec la langue.
 */
export const stickerArt = (id: StickerId, lang?: string): string => {
  const file = stickerById(id).file;
  return INTL_LANGS.has(uiLang(lang)) ? `/brand/${file.replace('stickers/', 'stickers/intl/')}` : `/brand/${file}`;
};
/** Libellé d'un sticker : en français, le nom historique (inchangé) ; sinon la traduction du kit V7. */
export const stickerLabel = (id: StickerId, lang?: string): string => {
  const l = uiLang(lang);
  return l === 'fr' ? stickerById(id).name : STICKER_LABELS[id][l];
};
const INTL_LANGS = new Set(['nl', 'en', 'es']);
