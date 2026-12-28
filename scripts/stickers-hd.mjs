// Les stickers publics en 1024 × 1024, transparents : ce que l'app iPhone partage, enregistre dans Photos et range dans WhatsApp (mobile/ios/App/App/Partage).
// Les 408 px de scripts/brand-png.mjs restent ceux de l'écran, du widget et d'iMessage. Sources : public/brand/ seulement. Un sticker secret n'a jamais de copie ici.
// Usage : node scripts/stickers-hd.mjs, après avoir ajouté ou changé un SVG.
import sharp from 'sharp';
import { mkdirSync, readdirSync, readFileSync } from 'node:fs';

const dir = new URL('../public/brand/stickers/', import.meta.url);
let n = 0;
for (const sub of ['', 'quartiers/', 'partenaires/', 'eclaireurs/', 'premium/']) {
  mkdirSync(new URL(`hd/${sub}`, dir), { recursive: true });
  for (const f of readdirSync(new URL(sub, dir)).filter((x) => x.endsWith('.svg'))) {
    await sharp(readFileSync(new URL(sub + f, dir)), { density: 288 }).resize(1024, 1024, { fit: 'contain', background: '#0000' })
      .png({ palette: true, quality: 100, effort: 10 }).toFile(new URL(`hd/${sub}${f.replace('.svg', '.png')}`, dir).pathname);
    n++;
  }
}
console.log(`${n} stickers en 1024 px dans public/brand/stickers/hd/`);
