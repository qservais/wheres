// Exporte le style de carte pour l'app iPhone. Relancer après tout changement : node scripts/map-style.mjs
// Le fond, les regroupements et les nombres viennent du site (src/lib/map-style.ts). Seuls les cafés changent : l'app plante ses épingles là où le site pose des ronds.
// tests/unit/map-style.test.ts échoue si le fichier embarqué n'est plus celui-ci.
import { appStyle } from '../src/lib/map-style.ts';

/** Les ronds des cafés, sur le site. */
const dots = new Set(['points', 'points-ring', 'sel', 'sel-ring']);

/** Les épingles du kit, la pointe sur la coordonnée. « pin-… » : des images que l'app fournit (MapCanvas), comme les nombres « n22 ». */
const pins = {
  id: 'points', type: 'symbol', source: 'cafes', filter: ['!', ['has', 'point_count']],
  layout: {
    'icon-image': ['case', ['get', 'visited'], 'pin-visited', 'pin-unvisited'],
    'icon-anchor': 'bottom', 'icon-allow-overlap': true, 'icon-ignore-placement': true, // aucune épingle ne disparaît, aucun nom de rue non plus
    'symbol-z-order': 'viewport-y', // la plus au sud passe devant, comme sur un vrai plan
  },
};

/** Le style embarqué. L'épingle choisie n'y est pas : c'est une vue, elle tombe et s'entoure de rayons. Sa source `sel` n'a donc plus d'emploi. */
export function iosStyle() {
  const { sel, ...sources } = appStyle().sources, style = appStyle();
  return { ...style, sources, layers: [...style.layers.filter((l) => !dots.has(l.id)), pins] };
}

if (globalThis.process?.argv?.[1]?.endsWith('map-style.mjs')) {
  const { writeFileSync } = await import('node:fs');
  const file = new URL('../mobile/ios/App/App/Map/carte-style.json', import.meta.url);
  writeFileSync(file, `${JSON.stringify(iosStyle(), null, 1)}\n`);
  console.log(`écrit : ${file.pathname}`);
}
