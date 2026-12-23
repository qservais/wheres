// Images de partage statiques (public/brand/og/*.png, 1200 × 630), générées par scripts/og-images.ts.
import pages from './og-pages.json';

/** Textes alternatifs : ce que l'image montre, titre compris. */
export const OG_ALT = {
  default: "Le guide indépendant des cafés de spécialité. À côté, le logo Where's Coffee? : un grain de café en casquette passe la tête au-dessus du nom.",
  passeport: "Ton passeport café : un tampon par café visité, des stickers à collectionner. La mascotte Where's Coffee?, un grain de café en casquette, tamponne un passeport.",
  classement: "Classement Where's Coffee? : seuls les cafés confirmés sur place comptent. La mascotte, un grain de café en casquette, brandit une coupe.",
  boutique: "Boutique Where's Coffee? : échange tes woffees contre des stickers pour ton passeport et les offres des cafés partenaires. La mascotte, un grain de café en casquette, lève les bras.",
  page: (h1: string) => `${h1} : une page du guide Where's Coffee?.`,
};

/** undefined tant que l'image n'a pas été générée (page thématique ou quartier apparue depuis) : la page garde alors son repli. */
export const ogImage = (name: string, alt: string) =>
  pages.includes(name) ? { src: `/brand/og/${name}.png`, alt, width: 1200, height: 630 } : undefined;
