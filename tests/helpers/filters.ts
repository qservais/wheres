import type { Page } from '@playwright/test';

/** Coche ou décoche un filtre dans la feuille « Filtres », puis la referme. */
export async function pick(page: Page, filter: string) {
  await page.locator('[data-pick-open]').click();
  await page.locator(`[data-filter="${filter}"]`).click();
  await page.locator('[data-pick-ok]').click();
}
