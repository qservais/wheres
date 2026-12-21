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

/** Les points du « cœur » : ceux dont la distance au barycentre ne dépasse pas le quantile `q` (écarte les cafés excentrés du cadrage). */
export function corePoints<T extends LatLon>(points: T[], q = 0.8): T[] {
  if (points.length < 3) return points;
  const mid = { lat: points.reduce((s, p) => s + p.lat, 0) / points.length, lon: points.reduce((s, p) => s + p.lon, 0) / points.length };
  const d = points.map((p) => haversineMeters(mid, p));
  const max = [...d].sort((a, b) => a - b)[Math.ceil(q * d.length) - 1];
  return points.filter((_, i) => d[i] <= max);
}

