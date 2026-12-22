import type { CapacitorConfig } from '@capacitor/cli';

// Le site EST l'app : la webview charge wheres.coffee, www/ ne sert qu'à la page hors ligne.
// WC_APP_URL=https://preprod.exemple/fr/ npx cap sync pour viser une préprod.
const url = process.env.WC_APP_URL || 'https://wheres.coffee/fr/';
const CREMA = '#F5EDDA';
// Le site reconnaît l'app à ce suffixe (src/lib/app.ts) : changer la forme casse le mode app.
const ua = (os: 'ios' | 'android') => `WheresCoffeeApp/1.0 (${os})`;

const config: CapacitorConfig = {
  appId: 'coffee.wheres.app',
  appName: "Where's Coffee?",
  webDir: 'www',
  backgroundColor: CREMA,
  server: {
    url,
    // iOS n'autorise d'office que les chemins sous celui de server.url (/fr/) : sans ceci, /api/ et les autres langues partiraient dans Safari.
    allowNavigation: [...new Set(['wheres.coffee', new URL(url).hostname])],
    errorPath: 'offline.html',
  },
  ios: {
    appendUserAgent: ua('ios'),
    // Le site gère lui-même env(safe-area-inset-*) : la webview ne décale rien.
    contentInset: 'never',
    // Sinon un appui long sur un lien ouvre l'aperçu Safari, hors de l'app.
    allowsLinkPreview: false,
  },
  android: {
    appendUserAgent: ua('android'),
    // Test de fumée seulement (CI) : ouvre l'inspection de la webview sur le build release, fermée sinon.
    ...(process.env.WC_FUMEE === '1' ? { webContentsDebuggingEnabled: true } : {}),
  },
  plugins: {
    SplashScreen: {
      // Le web masque le splash dès que la page est prête (src/scripts/native.ts) ; ce délai est le filet si le web ne répond pas.
      launchAutoHide: true,
      launchShowDuration: 3000,
      showSpinner: false,
      backgroundColor: CREMA,
    },
    SystemBars: {
      // Le site déclare viewport-fit=cover : le dire d'entrée évite un saut de mise en page au lancement sur Android.
      initialViewportFitValueHint: 'cover',
      // « LIGHT » = icônes sombres sur fond clair. Le site n'a pas de thème sombre : sans ceci, un téléphone en mode sombre
      // affiche des icônes blanches sur le papier Crema (splash, page hors ligne, barre de navigation Android).
      style: 'LIGHT',
    },
  },
};

export default config;
