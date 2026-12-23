import { devices, expect, test, type Page } from '@playwright/test';

// Feuille d'un sticker obtenu : il pivote avec le téléphone ou le doigt, un reflet le suit (StickerDetail.astro).
const ry = (page: Page) => page.locator('.sd-art').evaluate((el) => parseFloat(getComputedStyle(el).getPropertyValue('--ry')));
const lean = (page: Page, beta: number, gamma: number) =>
  page.evaluate(([b, g]) => { dispatchEvent(new DeviceOrientationEvent('deviceorientation', { beta: b, gamma: g })); }, [beta, gamma]);
const open = async (page: Page, state = 'obtenu') => {
  await page.goto('/fr/dev/stickers/');
  await page.locator(`[data-sticker-detail][data-state="${state}"]:has(img)`).first().click();
  await expect(page.locator('dialog.sd')).toBeVisible();
};

test('sticker obtenu : incliné avec le téléphone, borné, puis au repos à la fermeture', async ({ page }) => {
  await open(page);
  await expect(page.locator('.sd-shine')).toHaveCount(1);
  await lean(page, 50, 0); // position de repos
  await lean(page, 50, 10);
  expect(await ry(page)).toBeCloseTo(10, 0);
  await lean(page, 50, 80);
  expect(await ry(page)).toBe(24);
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog.sd')).toBeHidden();
  await lean(page, 50, -80);
  expect(await ry(page)).not.toBe(-24); // plus personne n'écoute
});

test('sticker obtenu : suit aussi le doigt ou la souris', async ({ page }) => {
  await open(page);
  const box = (await page.locator('.sd-art').boundingBox())!;
  await page.mouse.move(box.x + box.width * .9, box.y + box.height / 2);
  expect(await ry(page)).toBeGreaterThan(10);
});

test('sticker à gagner : ni relief ni reflet', async ({ page }) => {
  await open(page, 'à débloquer');
  await expect(page.locator('.sd-shine')).toHaveCount(0);
  await lean(page, 50, 0);
  await lean(page, 50, 20);
  expect(await ry(page)).toBeNaN();
});

test.describe('mouvement réduit', () => {
  test.use({ contextOptions: { reducedMotion: 'reduce' } });
  test('rien ne bouge', async ({ page }) => {
    await open(page);
    await lean(page, 50, 0);
    await lean(page, 50, 20);
    expect(await ry(page)).toBeNaN();
  });
});

test.describe('autorisation du mouvement sur iPhone', () => {
  const asked = async (page: Page) => {
    await page.addInitScript(() => { (DeviceOrientationEvent as any).requestPermission = () => { (window as any).asked = true; return Promise.resolve('granted'); }; });
    await open(page);
    return page.evaluate(() => Boolean((window as any).asked));
  };
  test('Safari : aucune fenêtre', async ({ page }) => { expect(await asked(page)).toBe(false); });
  test.describe('app', () => {
    test.use({ userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)` });
    test('demandée à la coque, qui l’accorde', async ({ page }) => { expect(await asked(page)).toBe(true); });
  });
});
