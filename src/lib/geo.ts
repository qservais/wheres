export interface LatLon { lat: number; lon: number }

const R = 6_371_008.8; // rayon terrestre moyen (m)
const rad = (d: number) => (d * Math.PI) / 180;

/** Distance orthodromique en mètres (haversine). */
export function haversineMeters(a: LatLon, b: LatLon): number {
  const dLat = rad(b.lat - a.lat);
  const dLon = rad(b.lon - a.lon);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}
