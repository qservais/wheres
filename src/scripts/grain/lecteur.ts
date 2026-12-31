// Le grain à l'écran : un SVG redessiné à chaque image dans la page, ou une toile pour l'introduction. Chargé seulement quand un geste joue.
import { type Forme, PAPIER } from './moteur';
import { GESTES, type NomGeste } from './gestes';

const NS = 'http://www.w3.org/2000/svg';
/** Le papier découpé suit la silhouette du moment : le contour de tout ce qui est dessiné, élargi de 3 px (repère 256). */
export const LISERE = 6;

/** Une feuille SVG de 256, qu'on redessine : les tracés sont réutilisés, aucun nœud n'est recréé. */
export function feuille(hote: HTMLElement | SVGElement, papier: boolean) {
  const svg = document.createElementNS(NS, 'svg'), traces: SVGPathElement[] = [], fond = papier ? document.createElementNS(NS, 'path') : null;
  svg.setAttribute('viewBox', '0 0 256 256'); svg.setAttribute('focusable', 'false'); svg.setAttribute('aria-hidden', 'true');
  svg.style.cssText = 'display:block;width:100%;height:100%;overflow:visible';
  if (fond) { for (const [k, v] of [['fill', PAPIER], ['stroke', PAPIER], ['stroke-width', String(LISERE)], ['stroke-linejoin', 'round']]) fond.setAttribute(k, v); svg.appendChild(fond); }
  hote.appendChild(svg);
  return {
    svg,
    dessiner(formes: Forme[]) {
      fond?.setAttribute('d', formes.map(([d]) => d).join(''));
      formes.forEach(([d, c], i) => {
        const p = traces[i] ?? (traces[i] = svg.appendChild(document.createElementNS(NS, 'path')));
        p.setAttribute('d', d); if (p.getAttribute('fill') !== c) p.setAttribute('fill', c);
      });
      for (let i = formes.length; i < traces.length; i++) traces[i].setAttribute('d', '');
    },
  };
}

/** La même chose sur une toile déjà placée : 256 unités de côté, depuis l'origine. */
export function surToile(c: CanvasRenderingContext2D, formes: Forme[], papier = true) {
  if (papier) {
    const p = new Path2D(formes.map(([d]) => d).join(''));
    c.fillStyle = c.strokeStyle = PAPIER; c.lineWidth = LISERE; c.lineJoin = 'round'; c.fill(p); c.stroke(p);
  }
  for (const [d, couleur] of formes) { c.fillStyle = couleur; c.fill(new Path2D(d)); }
}

export const image = (nom: NomGeste, t: number, enLAir = false) => GESTES[nom].image(t, enLAir);
export const GESTE = GESTES;
