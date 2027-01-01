// Écrit ce qui se calcule d'avance à partir du moteur du grain (src/scripts/grain) :
//   npx tsx scripts/grain-export.ts
// - public/motion/grain/<geste>.svg et <geste>-papier.svg : la pose fixe du site, exactement la dernière image du geste ;
// - design/grain/gestes.json et gestes.bin : les mêmes gestes pour l'app iPhone, 30 instants par seconde, dessinés par un Canvas natif.
//   L'app interpole entre deux instants : les tracés gardent le même nombre de points d'un instant à l'autre tant que leurs opérations sont les mêmes.
import { mkdirSync, writeFileSync } from 'node:fs';
import { GESTES, type Geste } from '../src/scripts/grain/gestes';
import { LISERE } from '../src/scripts/grain/lecteur';
import { PAPIER, type Forme } from '../src/scripts/grain/moteur';

const dossier = 'public/motion/grain';
mkdirSync(dossier, { recursive: true }); mkdirSync('design/grain', { recursive: true });
const court = (d: string) => d.replace(/-?\d+\.\d+/g, (n) => String(Math.round(+n * 10) / 10)).replace(/ (?=[MLCZ])/g, '');
const svg = (f: Forme[], papier: boolean) => {
  // deux formes de suite de la même couleur restent deux tracés : elles se recouvrent
  const fond = papier ? `<path d="${court(f.map(([d]) => d).join(''))}" fill="${PAPIER}" stroke="${PAPIER}" stroke-width="${LISERE}" stroke-linejoin="round"/>` : '';
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">${fond}${f.map(([d, c]) => `<path d="${court(d)}" fill="${c}"/>`).join('')}</svg>\n`;
};

const AVEC_SOL = ['photo', 'lookout', 'hat-tip', 'celebrate', 'orient', 'walk', 'paste', 'paste-side', 'paste-day', 'paste-side-day']; // ceux dont le trait de sol disparaît quand le grain quitte le sol
const OPS = 'MLCZ', PAS = 1000 / 30;
const tracés: { ops: string; couleur: number }[] = [], cles = new Map<string, number>(), couleurs: string[] = [], gestes: Record<string, unknown> = {};
const points: number[] = [], places = new Map<string, number>();
for (const [nom, g] of Object.entries<Geste>(GESTES)) {
  if (!nom.startsWith('paste')) for (const papier of [false, true]) writeFileSync(`${dossier}/${nom}${papier ? '-papier' : ''}.svg`, svg(g.image(g.duree), papier)); // « La une collée » finit hors de vue : pas de pose fixe
  if (nom === 'stamp') writeFileSync(`${dossier}/stamp-depart.svg`, svg(g.image(0), true)); // la page encore vierge
  const n = Math.ceil(g.duree / PAS), instants: number[] = [];
  for (let i = 0; i <= n; i++) instants.push(Math.min(g.duree, Math.round(i * PAS * 100) / 100));
  for (const t of [g.accent, ...(g.coupes ?? [])]) if (!instants.includes(t)) instants.push(t - .01, t); else if (t !== g.accent) instants.push(t - .01); // l'instant du choc ou du changement de dessin est exact, et rien ne le précède
  instants.sort((a, b) => a - b);
  const images = (enLAir: boolean) => instants.map((t) => g.image(t, enLAir).flatMap(([d, c]) => {
    const mots = d.match(/[MLCZ]|-?(?:\d*\.)?\d+/g)!, ops = mots.filter((m) => OPS.includes(m)).join(''), xy = mots.filter((m) => !OPS.includes(m)).map((v) => Math.round(+v * 64));
    if (!couleurs.includes(c)) couleurs.push(c);
    const cle = ops + c; if (!cles.has(cle)) { cles.set(cle, tracés.length); tracés.push({ ops, couleur: couleurs.indexOf(c) }); }
    const place = xy.join(); if (!places.has(place)) { places.set(place, points.length); points.push(...xy); }
    return [cles.get(cle)!, places.get(place)!];
  }));
  gestes[nom] = { nom: g.nom, duree: g.duree, accent: g.accent, instants, images: images(false), ...(AVEC_SOL.includes(nom) && { enLAir: images(true) }) };
}
const lire = 'gestes.<nom>.images[i], et enLAir[i] quand il ne touche plus le sol (sans son trait de sol) : suite de paires [tracé, début dans gestes.bin]. Un tracé = ses opérations (M et L : 1 point, C : 3 points, Z : aucun) et sa couleur. gestes.bin : Int16 petit-boutiste, x puis y, en 1/64 d’unité ; le dessin tient dans 256 x 256. On peint dans l’ordre, remplissage nonzero. Entre deux instants, si le n-ième tracé est le même, on interpole ses points en ligne droite ; sinon on garde l’instant d’avant.';
writeFileSync('design/grain/gestes.json', JSON.stringify({ lire, papier: { couleur: PAPIER, contour: LISERE }, couleurs, traces: tracés, gestes }) + '\n');
writeFileSync('design/grain/gestes.bin', Buffer.from(Int16Array.from(points).buffer));
console.log(tracés.length, 'tracés', points.length * 2, 'octets');
