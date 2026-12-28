// Exporte le style de carte du site (src/lib/map-style.ts) pour l'app iPhone. Relancer après tout changement : node scripts/map-style.mjs
// tests/unit/map-style.test.ts échoue si le fichier embarqué n'est plus celui du site.
import { writeFileSync } from 'node:fs';
import { appStyle } from '../src/lib/map-style.ts';

const file = new URL('../mobile/ios/App/App/Map/carte-style.json', import.meta.url);
writeFileSync(file, `${JSON.stringify(appStyle(), null, 1)}\n`);
console.log(`écrit : ${file.pathname}`);
