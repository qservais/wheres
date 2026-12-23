import { test, expect } from '@playwright/test';
import sharp from 'sharp';

// Chaque URL du sitemap doit répondre et se distinguer des autres : 200, un title, un seul H1 et un canonical à elle, sans doublon.
// Une page thématique ou quartier sous le seuil de 3 cafés n'est pas dans le sitemap : si elle y était, sa 404 ferait échouer ce test.
// Chacune annonce aussi une image de partage qui existe : bon type, et dimensions annoncées égales aux dimensions réelles.
test('sitemap : chaque URL répond 200, porte un title, un H1 et un canonical uniques, et une image de partage conforme', async ({ request }) => {
  test.setTimeout(600_000); // large : le serveur de dev rend chaque page à la demande
  const xml = await (await request.get('/sitemap.xml')).text();
  const locs = [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
  expect(locs).toContain('https://wheres.coffee/fr/belgique/liege/');
  expect(locs).toContain('https://wheres.coffee/fr/belgique/liege/cafes/brunch/');
  expect(locs).toContain('https://wheres.coffee/fr/belgique/liege/quartier/centre-carre/');
  expect(new Set(locs).size).toBe(locs.length);

  const text = (html: string, re: RegExp) => (html.match(re)?.[1] ?? '').replace(/<[^>]+>/g, '').replace(/\s+/g, ' ').trim();
  const seen = { title: new Map<string, string>(), h1: new Map<string, string>(), canonical: new Map<string, string>() };
  const shared = new Map<string, { loc: string; size: string }>();
  const og = (html: string, prop: string) => html.match(new RegExp(`<meta property="og:image${prop}" content="([^"]*)"`))?.[1] ?? '';
  // Par paquets de 8 : une soixantaine de pages rendues par le serveur, sans les enchaîner une à une.
  for (let i = 0; i < locs.length; i += 8) {
    const batch = await Promise.all(locs.slice(i, i + 8).map(async (loc) => { const res = await request.get(new URL(loc).pathname, { timeout: 120_000 }); return { loc, status: res.status(), html: await res.text() }; }));
    for (const { loc, status, html } of batch) {
      expect(status, loc).toBe(200);
      expect(html.match(/<h1[\s>]/g) ?? [], `un seul H1 : ${loc}`).toHaveLength(1);
      const found = { title: text(html, /<title>([\s\S]*?)<\/title>/), h1: text(html, /<h1[^>]*>([\s\S]*?)<\/h1>/), canonical: html.match(/<link rel="canonical" href="([^"]+)"/)?.[1] ?? '' };
      expect(found.canonical, loc).toBe(loc);
      expect(og(html, ''), `og:image : ${loc}`).toMatch(/^https:\/\/wheres\.coffee\//);
      expect(og(html, ':alt'), `og:image:alt : ${loc}`).not.toBe('');
      shared.set(og(html, ''), { loc, size: `${og(html, ':width')}x${og(html, ':height')}` });
      for (const k of ['title', 'h1', 'canonical'] as const) {
        expect(found[k], `${k} vide : ${loc}`).not.toBe('');
        expect(seen[k].get(found[k]), `${k} en double (« ${found[k]} ») : ${loc}`).toBeUndefined();
        seen[k].set(found[k], loc);
      }
    }
  }
  for (const [src, { loc, size }] of shared) {
    const { pathname, search } = new URL(src);
    const res = await request.get(pathname + search);
    expect(res.status(), `${src} (${loc})`).toBe(200);
    const type = res.headers()['content-type'];
    // Seul cas sans dimensions : la photo d'une fiche dont la variante de partage n'est pas encore dans R2 (scripts/ops/media-variants.ts).
    if (pathname.endsWith('.webp')) { expect(type, src).toMatch(/^image\//); expect(size, src).toBe('x'); continue; }
    const real = await sharp(await res.body()).metadata();
    expect(type, src).toBe({ png: 'image/png', jpg: 'image/jpeg' }[pathname.split('.').pop()!]);
    expect(`image/${real.format}`, src).toBe(type);
    expect(size, `${src} (${loc})`).toBe(`${real.width}x${real.height}`);
  }
});
