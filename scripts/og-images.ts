// Images de partage (aperçu d'un lien dans une messagerie), 1200 × 630 : public/brand/og-default.png et public/brand/og/*.png.
// Rien n'est dessiné ici : chaque image est une page HTML qui compose le kit (logo, mascotte ou sticker, damier) avec les tokens
// et les polices du site, photographiée par Playwright. La base (lecture seule) donne les pages thématiques et quartier qui existent.
// Usage : npx tsx scripts/og-images.ts [--env dev|prod] [--out <dossier de contrôle>]
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { chromium } from '@playwright/test';
import sharp from 'sharp';
import { loadGraph } from '../src/lib/linking';
import { OG_ALT } from '../src/lib/og';
import { badgeArtSrc } from '../src/lib/stickers';
import { run } from './ops/_cli';

const root = path.resolve(import.meta.dirname, '..');
const pub = path.join(root, 'public');
const tokens = readFileSync(path.join(root, 'src/styles/tokens.css'), 'utf8');

type Panel = 'miel' | 'cobalt' | 'praline';
interface Card { name: string; title: string; sub?: string; art: string; panel: Panel; alt: string }

// Visuel du kit par thème ; un thème absent d'ici prend la mascotte « Découvrir ». Un quartier prend son sticker (badgeArtSrc).
const THEME_ART: Record<string, [string, Panel]> = {
  specialite: ['stickers/46-specialite.svg', 'miel'],
  brunch: ['stickers/19-brunch.svg', 'cobalt'],
  terrasse: ['mascots/05-coffee-break.svg', 'miel'],
  matcha: ['stickers/18-matcha-club.svg', 'praline'],
  torrefacteurs: ['stickers/23-torrefie.svg', 'miel'],
  'chiens-admis': ['mascots/06-favorite.svg', 'praline'],
  'ouvert-dimanche': ['stickers/28-weekend-cafe.svg', 'cobalt'],
  'gare-guillemins': ['stickers/quartiers/guillemins.svg', 'miel'],
};

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
const html = (c: Card) => `<!doctype html><html lang="fr"><meta charset="utf-8"><style>${tokens}
  body { width: 1200px; height: 630px; overflow: hidden; display: grid; grid-template: 1fr auto / minmax(0, 1fr) 440px; }
  .txt { display: flex; flex-direction: column; gap: 28px; padding: 52px 48px 44px 64px; min-height: 0; }
  .logo { width: 330px; }
  .mid { flex: 1; min-height: 0; display: flex; flex-direction: column; justify-content: center; gap: 24px; }
  h1 { font-size: 104px; overflow-wrap: normal; } /* un mot trop long réduit le titre au lieu de se couper */
  .sub { margin: 0; font: 600 36px/1.3 var(--font-ui); text-wrap: balance; hyphens: manual; }
  .panel { display: grid; place-items: center; background: var(--${c.panel}); border-left: 3px solid var(--ink); }
  .panel img { width: 340px; }
  .panel img[src*="/stickers/"] { rotate: -3deg; }
  /* Mascotte : sur un disque de papier, comme dans les replis du kit (fallback/cafe-praline.svg). */
  .panel img[src*="/mascots/"] { width: 370px; padding: 40px; border-radius: 50%; background: var(--paper); }
  .panel img[src*="/logos/"] { width: 370px; }
  .checker { --sq: 20px; grid-column: 1 / -1; }
</style>
<div class="txt">
  ${c.name === 'og-default' ? '' : '<img class="logo" src="/brand/logos/logo-horizontal.svg" alt="">'}
  <div class="mid"><h1>${esc(c.title)}</h1>${c.sub ? `<p class="sub">${esc(c.sub)}</p>` : ''}</div>
</div>
<div class="panel"><img src="/brand/${c.art}" alt=""></div>
<div class="checker"></div>`;

await run(
  'npx tsx scripts/og-images.ts [--env dev|prod] [--out <dossier>]\n  --out : copie aussi chaque image dans ce dossier (planche de contrôle)',
  { out: { type: 'string' } },
  async ({ db, args }) => {
    const cards: Card[] = [
      { name: 'og-default', title: 'Le guide indépendant des cafés de spécialité', art: 'logos/logo-primary-inverse.svg', panel: 'cobalt', alt: OG_ALT.default },
      { name: 'og/passeport', title: 'Ton passeport café', sub: 'Un tampon par café visité, des stickers à collectionner.', art: 'mascots/07-check-in.svg', panel: 'miel', alt: OG_ALT.passeport },
      { name: 'og/classement', title: 'Classement', sub: 'Seuls les cafés confirmés sur place comptent.', art: 'mascots/24-trophy.svg', panel: 'miel', alt: OG_ALT.classement },
      { name: 'og/boutique', title: 'Boutique', sub: 'Échange tes woffees contre des stickers pour ton passeport et les offres des cafés partenaires.', art: 'mascots/22-celebrate.svg', panel: 'praline', alt: OG_ALT.boutique },
      ...(await loadGraph(db)).cities.flatMap((city) => city.pages.map((p): Card => {
        const [art, panel] = p.kind === 'quartier'
          ? [badgeArtSrc(`quartier:${city.slug}:${p.slug}`)?.replace('/brand/', '') ?? 'mascots/04-nearby.svg', 'miel' as const]
          : THEME_ART[p.slug] ?? ['mascots/01-discover.svg', 'miel' as const];
        return { name: `og/${city.slug}-${p.kind}-${p.slug}`, title: p.h1, art, panel, alt: OG_ALT.page(p.h1) };
      })),
    ];
    const browser = await chromium.launch();
    const page = await browser.newPage({ viewport: { width: 1200, height: 630 } });
    let current = '';
    // Origine fictive : la page et ses fichiers (polices, SVG du kit) sortent de public/, sans serveur.
    await page.route('http://og.local/**', (r) => {
      const p = new URL(r.request().url()).pathname;
      return p === '/' ? r.fulfill({ contentType: 'text/html', body: current }) : r.fulfill({ path: path.join(pub, p) });
    });
    const sizes: Record<string, number> = {};
    for (const c of cards) {
      current = html(c);
      await page.goto('http://og.local/', { waitUntil: 'networkidle' });
      await page.evaluate(async () => {
        await document.fonts.ready;
        // Le titre prend la plus grande taille qui tient dans sa colonne ; jamais sous 60 px, soit 15 px dans une vignette de 300 px de large.
        const h1 = document.querySelector('h1')!, mid = document.querySelector('.mid')!;
        for (let s = 104; s >= 60 && (s === 104 || mid.scrollHeight > mid.clientHeight || h1.scrollWidth > h1.clientWidth); s -= 4) h1.style.fontSize = `${s}px`;
        if (mid.scrollHeight > mid.clientHeight || h1.scrollWidth > h1.clientWidth) throw new Error(`le titre ne tient pas : ${h1.textContent}`);
      });
      // Aplats : une palette suffit, l'image pèse quelques dizaines de Ko.
      const png = await sharp(await page.screenshot()).png({ palette: true }).toBuffer();
      const file = path.join(pub, 'brand', `${c.name}.png`);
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
