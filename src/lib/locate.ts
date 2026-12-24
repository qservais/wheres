// Position du visiteur, côté navigateur uniquement : jamais envoyée au serveur ni mise dans l'URL.
export type Pos = { lat: number; lon: number };

const DENIED = 1;

export function locateMessage(code: number): string {
  return code === DENIED
    ? document.documentElement.dataset.app
      ? "Localisation refusée. Autorise-la pour Where’s Coffee? dans les réglages de ton téléphone, puis réessaie."
      : "Localisation refusée. Autorise-la pour wheres.coffee dans les réglages du navigateur (iPhone : Réglages › Confidentialité › Service de localisation › Safari), puis réessaie."
    : "Impossible de te trouver pour l'instant. Réessaie dans un instant, ou choisis une ville.";
}

function once(opts: PositionOptions): Promise<Pos> {
  return new Promise((resolve, reject) =>
    navigator.geolocation.getCurrentPosition(
      (p) => resolve({ lat: p.coords.latitude, lon: p.coords.longitude }),
      reject,
      opts,
    ),
  );
}

// Un premier essai rapide (position réseau, cache 5 min), puis un second en GPS si le premier expire ou échoue.
export async function locate(): Promise<Pos> {
  if (!('geolocation' in navigator)) throw { code: 2 };
  try {
    return await once({ enableHighAccuracy: false, timeout: 8000, maximumAge: 300000 });
  } catch (e) {
    if ((e as GeolocationPositionError).code === DENIED) throw e;
    return once({ enableHighAccuracy: true, timeout: 20000, maximumAge: 0 });
  }
}

/** Localisation déjà permise ? Ne pose jamais la question. Dans l'app iPhone, c'est la coque qui le sait (NearbyPlugin.swift). */
export async function locationAllowed(): Promise<boolean> {
  if (document.documentElement.dataset.app === 'ios') return Boolean((await (globalThis as any).Capacitor?.Plugins?.Nearby?.status?.().catch(() => null))?.location);
  return (await navigator.permissions?.query({ name: 'geolocation' }).catch(() => null))?.state === 'granted';
}
