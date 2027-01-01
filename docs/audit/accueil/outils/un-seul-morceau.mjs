// Le grain reste-t-il d'un seul morceau ? À chaque image (60 par seconde), on dessine les gestes de l'introduction et on compte les morceaux de dessin séparés :
// corps, bras, mains, jambes et pieds ne doivent en faire qu'un. Les trois éclats du guet et le trait de sol sont écartés avant de compter.
//   node docs/audit/accueil/outils/un-seul-morceau.mjs        (serveur de développement ouvert sur le port 4321)
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT ?? 'playwright');
const b = await chromium.launch(), p = await b.newPage();
await p.goto('http://localhost:4321/robots.txt');
const bilan = await p.evaluate(async () => {
  const { GESTES } = await import('/src/scripts/grain/gestes.ts'), N = 640, c = Object.assign(document.createElement('canvas'), { width: N, height: N }).getContext('2d', { willReadFrequently: true }), r = {};
  for (const nom of ['paste', 'paste-side', 'paste-day', 'paste-side-day', 'lookout']) {
    const g = GESTES[nom], defauts = []; let images = 0;
    for (let t = 0; t <= g.duree; t += 1000 / 60, images++) {
      const saute = nom.startsWith('paste') && t >= g.duree - 174;
      c.setTransform(1, 0, 0, 1, 0, 0); c.clearRect(0, 0, N, N); c.setTransform(1.2, 0, 0, 1.2, 290, 200);
      for (const [d, couleur] of g.image(t, saute)) { c.fillStyle = couleur; c.fill(new Path2D(d)); }
      const a = c.getImageData(0, 0, N, N).data, vu = new Uint8Array(N * N), morceaux = [];
      for (let i = 0; i < N * N; i++) if (a[4 * i + 3] > 100 && !vu[i]) {
        const pile = [i]; vu[i] = 1; let n = 0, x0 = N, x1 = 0, y0 = N, y1 = 0;
        while (pile.length) { const j = pile.pop(), x = j % N, y = (j / N) | 0; n++; x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
          for (const k of [j - 1, j + 1, j - N, j + N]) if (k >= 0 && k < N * N && !vu[k] && a[4 * k + 3] > 100) { vu[k] = 1; pile.push(k); } }
        morceaux.push({ n, x: [x0, x1].map((x) => Math.round((x - 290) / 1.2)), y: [y0, y1].map((y) => Math.round((y - 200) / 1.2)) });
      }
      const reste = morceaux.sort((m, q) => q.n - m.n).slice(1).filter((m) => m.n > 12 && !(m.y[0] > 228) && !((t < 130 || nom === 'lookout') && m.n < 400 && m.x[1] < 75 && m.y[1] < 80));
      if (reste.length) defauts.push([Math.round(t), reste]);
    }
    r[nom] = { images, defauts };
  }
  return r;
});
for (const [nom, { images, defauts }] of Object.entries(bilan)) console.log(nom, ':', images, 'images,', defauts.length, 'où un morceau est détaché', defauts.length ? JSON.stringify(defauts.slice(0, 12)) : '');
await b.close();
