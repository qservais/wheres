// Images de partage statiques : public/brand/og-default.png et public/brand/og/*.png (gabarit : scripts/og-card.ts).
// La base (lecture seule) donne les pages thématiques et quartier qui existent. Les fiches café ont la leur dans R2 (scripts/ops/media-variants.ts).
// Usage : npx tsx scripts/og-images.ts [--env dev|prod] [--out <dossier de contrôle>]
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import sharp from 'sharp';
import { loadGraph } from '../src/lib/linking';
import { badgeArtSrc } from '../src/lib/stickers';
import { openCards, type Card } from './og-card';
import { run } from './ops/_cli';

const root = path.resolve(import.meta.dirname, '..');
type Kit = Extract<Card['art'], { kit: string }>;
const kit = (file: string, panel: Kit['panel']): Kit => ({ kit: file, panel });

// Visuel du kit par thème ; un thème absent d'ici prend la mascotte « Découvrir ». Un quartier prend son sticker (badgeArtSrc), sur Miel, sauf celui qui est déjà jaune.
const THEME_ART: Record<string, Kit> = {
  specialite: kit('stickers/46-specialite.svg', 'miel'),
  brunch: kit('stickers/19-brunch.svg', 'cobalt'),
  terrasse: kit('mascots/05-coffee-break.svg', 'miel'),
  matcha: kit('stickers/18-matcha-club.svg', 'praline'),
  torrefacteurs: kit('stickers/23-torrefie.svg', 'miel'),
  'chiens-admis': kit('mascots/06-favorite.svg', 'praline'),
  'ouvert-dimanche': kit('stickers/28-weekend-cafe.svg', 'cobalt'),
  travailler: kit('mascots/18-latte.svg', 'cobalt'),
  'gare-guillemins': kit('stickers/quartiers/guillemins.svg', 'miel'),
};

await run(
  'npx tsx scripts/og-images.ts [--env dev|prod] [--out <dossier>]\n  --out : copie aussi chaque image dans ce dossier (planche de contrôle)',
  { out: { type: 'string' } },
  'lecture',
  async ({ db, args }) => {
    const cards: (Card & { name: string })[] = [
      { name: 'og-default', title: 'Le guide indépendant des cafés de spécialité', logo: false, art: kit('logos/logo-primary-inverse.svg', 'cobalt') },
      { name: 'og/passeport', title: 'Ton passeport café', sub: 'Un tampon par café visité, des stickers à collectionner.', art: kit('mascots/07-check-in.svg', 'miel') },
      { name: 'og/classement', title: 'Classement', sub: 'Seuls les cafés confirmés sur place comptent.', art: kit('mascots/24-trophy.svg', 'miel') },
      { name: 'og/boutique', title: 'Boutique', sub: 'Échange tes woffees contre des stickers pour ton passeport et les offres des cafés partenaires.', art: kit('mascots/22-celebrate.svg', 'praline') },
      ...(await loadGraph(db)).cities.flatMap((city) => city.pages.map((p) => ({
        name: `og/${city.slug}-${p.kind}-${p.slug}`, title: p.h1,
        art: p.kind === 'quartier' ? kit(badgeArtSrc(`quartier:${city.slug}:${p.slug}`)?.replace('/brand/', '').replace(/\?.*$/, '') ?? 'mascots/04-nearby.svg', ['saint-jacques-avroy', 'centre'].includes(p.slug) ? 'cobalt' : 'miel') : THEME_ART[p.slug] ?? kit('mascots/01-discover.svg', 'miel'),
      }))),
    ];
    const browser = await openCards();
    const sizes: Record<string, number> = {};
    for (const c of cards) {
      // Aplats : une palette suffit, l'image pèse quelques dizaines de Ko.
      const png = await sharp(await browser.shot(c)).png({ palette: true }).toBuffer();
      const file = path.join(root, 'public/brand', `${c.name}.png`);
      mkdirSync(path.dirname(file), { recursive: true });
      writeFileSync(file, png);
      if (args.out) { mkdirSync(String(args.out), { recursive: true }); writeFileSync(path.join(String(args.out), `${path.basename(c.name)}.png`), png); }
      sizes[c.name] = Math.round(png.length / 1024);
    }
    await browser.close();
    // La liste des images générées : une page sans image garde son repli (src/lib/og.ts).
    writeFileSync(path.join(root, 'src/lib/og-pages.json'), `${JSON.stringify(cards.map((c) => c.name).filter((n) => n.startsWith('og/')).map((n) => n.slice(3)).sort(), null, 2)}\n`);
    return { images: cards.length, ko: sizes };
  },
);
