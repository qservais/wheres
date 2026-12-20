// Itinéraire : liens universels, sans clé ni appel d'API. L'app choisie calcule le trajet.
export type DirectionsApp = 'google' | 'apple' | 'waze' | 'citymapper';

export function directionsLinks(lat: number, lon: number, name: string): { app: DirectionsApp; label: string; href: string }[] {
  const ll = `${lat},${lon}`;
  const n = encodeURIComponent(name);
  return [
    { app: 'google', label: 'Google Maps', href: `https://www.google.com/maps/dir/?api=1&destination=${ll}` },
    { app: 'apple', label: 'Plans', href: `https://maps.apple.com/?daddr=${ll}&q=${n}` },
    { app: 'waze', label: 'Waze', href: `https://waze.com/ul?ll=${ll}&navigate=yes` },
    { app: 'citymapper', label: 'Citymapper', href: `https://citymapper.com/directions?endcoord=${ll}&endname=${n}` },
  ];
}
