import { devices, expect, test } from '@playwright/test';

// Feuille d'un sticker : le dessin tel qu'il est imprimé, mat et immobile (StickerDetail.astro). Ni reflet, ni inclinaison, ni capteur.
for (const state of ['obtenu', 'à débloquer']) test(`sticker ${state} : ni reflet ni relief, quoi que fasse le téléphone ou la souris`, async ({ page }) => {
  await page.goto('/fr/dev/stickers/');
  await page.locator(`[data-sticker-detail][data-state="${state}"]:has(img)`).first().click();
  const art = page.locator('dialog.sd .sd-art');
  await expect(art.locator('img')).toBeVisible();
  await expect(art.locator('> *')).toHaveCount(1);
  await page.locator('dialog.sd').evaluate((d) => Promise.all(d.getAnimations().map((x) => x.finished))); // fin de l'ouverture
  const look = () => art.locator('img').evaluate((el) => { const c = getComputedStyle(el), r = el.getBoundingClientRect(); return [c.transform, c.filter, r.x, r.y, r.width, r.height].join(); });
  const rest = await look();
  await page.evaluate(() => { for (const gamma of [0, 20, 80]) dispatchEvent(new DeviceOrientationEvent('deviceorientation', { beta: 50, gamma })); });
  const box = (await art.boundingBox())!;
  await page.mouse.move(box.x + box.width * .9, box.y + 20);
  expect(await look()).toBe(rest);
});

test.describe('app iPhone', () => {
  test.use({ userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)` });
  test('le capteur de mouvement n’est jamais demandé', async ({ page }) => {
    await page.addInitScript(() => { (DeviceOrientationEvent as any).requestPermission = () => { (window as any).asked = true; return Promise.resolve('granted'); }; });
    await page.goto('/fr/dev/stickers/');
    await page.locator('[data-sticker-detail][data-state="obtenu"]:has(img)').first().click();
    await expect(page.locator('dialog.sd')).toBeVisible();
    expect(await page.evaluate(() => Boolean((window as any).asked))).toBe(false);
  });
});
