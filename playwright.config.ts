import { defineConfig, devices } from '@playwright/test';

const baseURL = process.env.BASE_URL ?? 'http://localhost:4321';

export default defineConfig({
  testDir: 'tests/e2e',
  fullyParallel: true,
  reporter: 'list',
  use: {
    baseURL, trace: 'retain-on-failure',
    // L'intro animée de l'accueil est marquée « déjà vue » partout, sauf dans intro.spec.ts qui teste ses règles.
    storageState: { cookies: [], origins: [{ origin: baseURL, localStorage: [{ name: 'wc:intro:v1:seen', value: '1' }, { name: 'wc:intro:v1:last-shown', value: '9999999999999' }, { name: 'wc:mesure', value: '{"ok":false,"at":9999999999999}' }] }] },
  },
  projects: [
    // Mobile d'abord : 390 × 844.
    { name: 'mobile', testIgnore: /(app-mode|ecrans|onglets)\.spec\.ts$/, use: { ...devices['iPhone 13'], viewport: { width: 390, height: 844 }, browserName: 'chromium' } },
    // Les mêmes écrans ailleurs : moteur de Safari, bureau, tablette, petit téléphone.
    { name: 'webkit', testMatch: /(rebonjour|cartes-centrees|ecrans|onglets|bons|tampon|recherche-envies|prochaine-ouverture|parcours-terrain|creneau|ticket-court|selection|cafe-dapres|comme-dhab|manies|pres)\.spec\.ts$/, use: { ...devices['iPhone 13'] } },
    { name: 'bureau', testMatch: /ecrans\.spec\.ts$/, use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 800 } } },
    { name: 'tablette', testMatch: /ecrans\.spec\.ts$/, use: { ...devices['iPad Mini'], browserName: 'chromium' } },
    { name: 'petit', testMatch: /ecrans\.spec\.ts$/, use: { ...devices['iPhone SE'], viewport: { width: 320, height: 568 }, browserName: 'chromium' } },
    // Coque Capacitor (mobile/) : même gabarit, User-Agent suffixé comme la vraie app. Règle de parité : toute nouvelle page repasse ici.
    { name: 'app', testMatch: /app-mode\.spec\.ts$/, use: { ...devices['iPhone 13'], viewport: { width: 390, height: 844 }, browserName: 'chromium', userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)` } },
  ],
  webServer: process.env.BASE_URL
    ? undefined
    : { command: 'npm run dev', url: 'http://localhost:4321/fr/', reuseExistingServer: true, timeout: 120_000 },
});
