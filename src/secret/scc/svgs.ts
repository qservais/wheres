// Visuels PRIVÉS du Secret Coffee Club : chargés seulement par la route /api/scc/<id>.svg (contrôle de propriété).
import s01 from './scc_01_d7631e15eb.svg?raw';
import s02 from './scc_02_bd69905fff.svg?raw';
import s03 from './scc_03_2118a24277.svg?raw';
import s04 from './scc_04_f050a9a83b.svg?raw';
import s05 from './scc_05_529e21305e.svg?raw';
import s06 from './scc_06_ec3fd467e6.svg?raw';
import s07 from './scc_07_a863fb1fbc.svg?raw';
import s08 from './scc_08_90e563aff0.svg?raw';
import s09 from './scc_09_44418636c2.svg?raw';
import s10 from './scc_10_911db7622c.svg?raw';
import s11 from './scc_11_5be3bd8229.svg?raw';
import s12 from './scc_12_1b03c6a7c4.svg?raw';
import s13 from './scc_13_a289960e0c.svg?raw';
import s14 from './scc_14_280a2d80f7.svg?raw';
import { SCC, type SecretId } from './catalog';

export const SECRET_SVGS: Record<SecretId, string> = {
  [SCC.monQg]: s01,
  [SCC.toujoursLa]: s02,
  [SCC.revenant]: s03,
  [SCC.avantLaVille]: s04,
  [SCC.dernierRayon]: s05,
  [SCC.zigzag]: s06,
  [SCC.horsDeMaBulle]: s07,
  [SCC.coche]: s08,
  [SCC.routine]: s09,
  [SCC.motJuste]: s10,
  [SCC.dimancheClub]: s11,
  [SCC.pingPong]: s12,
  [SCC.doubleEscale]: s13,
  [SCC.jackpot]: s14,
};

// Déclinaisons internationales V7 (nl/en/es), même schéma opaque : intl/<id>.svg. Serveur uniquement, comme ci-dessus.
const INTL = import.meta.glob('./intl/scc_*.svg', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;
export const SECRET_SVGS_INTL = Object.fromEntries(
  Object.entries(INTL).map(([p, svg]) => [p.slice('./intl/'.length, -'.svg'.length), svg]),
) as Record<SecretId, string>;

/** SVG d'un secret pour une langue : original FR, sinon variante internationale (repli FR si absente). */
export const secretSvg = (id: SecretId, lang?: string | null): string =>
  (lang && ['nl', 'en', 'es'].includes(lang) && SECRET_SVGS_INTL[id]) || SECRET_SVGS[id];
