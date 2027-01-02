import { test, expect } from '@playwright/test';

test('smoke : /fr/ répond, logo et barre d’onglets basse', async ({ page }) => {
  const res = await page.goto('/fr/');
  expect(res?.status()).toBe(200);

  // Au téléphone, le nom du guide ouvre la page (l'en-tête du site laisse la place à la ville) ; ailleurs, le logo ramène ici.
  await expect(page.getByRole('heading', { level: 1, name: /Where's Coffee\?/ })).toBeVisible();

  const nav = page.getByRole('navigation', { name: 'Navigation principale' });
  const links = nav.getByRole('link');
  await expect(links).toHaveText([/Explorer/, /Carte/, /Passeport/, /Moi/]);

  const vh = page.viewportSize()!.height;
  for (const link of await links.all()) {
    const box = (await link.boundingBox())!;
    expect(box.height).toBeGreaterThanOrEqual(44);
    expect(box.y + box.height).toBeGreaterThan(vh - 120); // barre en bas de l'écran
  }
});

test('favicon.ico répond ; le manifest démarre sur /fr/ sans redirection et tutoie', async ({ request }) => {
  expect((await request.get('/favicon.ico')).status()).toBe(200);
  const m = await (await request.get('/brand/manifest.webmanifest')).json();
  expect(m.start_url).toBe('/fr/');
  expect((await request.get(m.start_url, { maxRedirects: 0 })).status()).toBe(200);
  expect(m.name).toBe("Where's Coffee?");
  expect(m.description).not.toMatch(/vous|votre|ez\b/i);
});

test('titres de section : le scotch reste au-dessus des accents (« TORRÉFIÉ », pas « TORRÉFIE »)', async ({ page }) => {
  for (const width of [320, 390, 768, 1440]) {
    await page.setViewportSize({ width, height: 844 });
    await page.goto('/fr/belgique/liege/');
    await page.evaluate(() => document.fonts.ready);
    // Marge, en px, entre le coin le plus bas du scotch incliné et le haut d'un accent de capitale de la première ligne.
    const gaps = await page.locator('.section-label .sl').evaluateAll((els) => els.map((sl) => {
      const tape = getComputedStyle(sl, '::before'), paper = getComputedStyle(sl.querySelector('.paper')!);
      const c = document.createElement('canvas').getContext('2d')!;
      c.font = `${paper.fontWeight} ${paper.fontSize} ${paper.fontFamily}`;
      const m = c.measureText('É');
      const accentTop = parseFloat(paper.paddingTop) + (parseFloat(paper.lineHeight) - m.fontBoundingBoxAscent - m.fontBoundingBoxDescent) / 2 + m.fontBoundingBoxAscent - m.actualBoundingBoxAscent;
      const tapeBottom = parseFloat(tape.top) + parseFloat(tape.height) + (parseFloat(tape.width) / 2) * Math.sin((Math.abs(parseFloat(tape.rotate)) * Math.PI) / 180);
      return accentTop - tapeBottom;
    }));
    expect(gaps.length).toBeGreaterThan(3);
    for (const g of gaps) expect(g).toBeGreaterThan(1);
  }
});
