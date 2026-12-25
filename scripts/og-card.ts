// Gabarit commun des images de partage (aperçu d'un lien dans une messagerie), 1200 × 630.
// Rien n'est dessiné ici : une page HTML compose le kit (logo, mascotte ou sticker, damier) ou la photo d'un café avec les tokens
// et les polices du site, et Playwright la photographie. Sert aux images statiques (og-images.ts) et aux fiches (ops/media-variants.ts).
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { chromium } from '@playwright/test';
import { OG_SIZE } from '../src/domain/cafes';

const root = path.resolve(import.meta.dirname, '..');
const pub = path.join(root, 'public');
const tokens = readFileSync(path.join(root, 'src/styles/tokens.css'), 'utf8');

export interface Card {
  title: string;
  /** Suite du titre, plus petite : l'antenne d'une enseigne à plusieurs adresses. */
  branch?: string | null;
  sub?: string;
  /** false : l'image par défaut, dont le visuel est déjà le logo. */
  logo?: boolean;
  /** Un visuel du kit (chemin sous public/brand/) sur un aplat, ou la photo d'un café dans un cadre portrait. */
  art: { kit: string; panel: 'miel' | 'cobalt' | 'praline' } | { photo: Buffer; focal?: { x: number; y: number } };
}

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
const html = (c: Card) => `<!doctype html><html lang="fr"><meta charset="utf-8"><style>${tokens}
  body { width: ${OG_SIZE.width}px; height: ${OG_SIZE.height}px; overflow: hidden; display: grid; grid-template: minmax(0, 1fr) auto / minmax(0, 1fr) auto; }
  .txt { display: flex; flex-direction: column; gap: 28px; padding: 52px 48px 44px 64px; min-height: 0; }
  .logo { width: 330px; }
  .mid { flex: 1; min-height: 0; display: flex; flex-direction: column; justify-content: center; gap: 24px; }
  h1 { font-size: 104px; overflow-wrap: normal; } /* un mot trop long réduit le titre au lieu de se couper */
  h1 span { display: block; margin-top: .25em; font-size: .6em; }
  .sub { margin: 0; font: 600 36px/1.3 var(--font-ui); text-wrap: balance; hyphens: manual; }
  .panel { width: 440px; display: grid; place-items: center; border-left: 3px solid var(--ink); }
  .panel img { width: 340px; }
  .panel img[src*="/stickers/"] { rotate: -3deg; }
  /* Mascotte : sur un disque de papier, comme dans les replis du kit (fallback/cafe-praline.svg). */
  .panel img[src*="/mascots/"] { width: 370px; padding: 40px; border-radius: 50%; background: var(--paper); }
  .panel img[src*="/logos/"] { width: 370px; }
  .checker { --sq: 20px; grid-column: 1 / -1; }
  /* Photo : les couvertures sont en 4:5, le cadre aussi (500 × 630) ; elle prend toute la hauteur, le damier reste sous le texte. */
  .panel.photo { width: 500px; grid-row: 1 / 3; grid-column: 2; }
  .panel.photo img { width: 100%; height: ${OG_SIZE.height}px; object-fit: cover; }
  .panel.photo + .checker { grid-column: 1; }
</style>
<div class="txt">
  ${c.logo === false ? '' : '<img class="logo" src="/brand/logos/logo-horizontal.svg" alt="">'}
  <div class="mid"><h1>${esc(c.title)}${c.branch ? `<span>${esc(c.branch)}</span>` : ''}</h1>${c.sub ? `<p class="sub">${esc(c.sub)}</p>` : ''}</div>
</div>
${'photo' in c.art ? `<div class="panel photo"><img src="/photo" alt=""${c.art.focal ? ` style="object-position: ${c.art.focal.x * 100}% ${c.art.focal.y * 100}%"` : ''}></div>` : `<div class="panel" style="background: var(--${c.art.panel})"><img src="/brand/${c.art.kit}" alt=""></div>`}
<div class="checker"></div>`;

/** Ouvre un navigateur ; `shot` rend une carte en PNG (une à la fois : les appels simultanés font la queue). */
export async function openCards() {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: OG_SIZE });
  let card: Card, queue: Promise<unknown> = Promise.resolve();
  // Origine fictive : la page, ses fichiers (polices, SVG du kit) et la photo sortent de public/ et de la mémoire, sans serveur.
  await page.route('http://og.local/**', (r) => {
    const p = new URL(r.request().url()).pathname;
    if (p === '/') return r.fulfill({ contentType: 'text/html', body: html(card) });
    return p === '/photo' && 'photo' in card.art ? r.fulfill({ body: card.art.photo }) : r.fulfill({ path: path.join(pub, p) });
  });
  const render = async (c: Card) => {
    card = c;
    await page.goto('http://og.local/', { waitUntil: 'networkidle' });
    await page.evaluate(async () => {
      await document.fonts.ready;
      // Le titre prend la plus grande taille qui tient dans sa colonne, jamais sous 60 px (15 px dans une vignette de 300 px de large).
      // S'il ne tient toujours pas, on s'arrête : un titre rogné ne sort jamais.
      const h1 = document.querySelector('h1')!, mid = document.querySelector('.mid')!;
      for (let s = 104; (mid.scrollHeight > mid.clientHeight || h1.scrollWidth > h1.clientWidth) && s > 60;) h1.style.fontSize = `${s -= 4}px`;
      if (mid.scrollHeight > mid.clientHeight || h1.scrollWidth > h1.clientWidth) throw new Error(`le titre ne tient pas : ${h1.textContent}`);
    });
    return page.screenshot();
  };
  return {
    shot: (c: Card) => { const out = queue.then(() => render(c)); queue = out.catch(() => {}); return out; },
    close: () => browser.close(),
  };
}
