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

/**
 * Projection équirectangulaire locale (x ∝ lon·cos(lat0), y ∝ −lat) dans une boîte w×h, échelle uniforme.
 * Le cadrage se fait sur `corePoints` ; les cafés excentrés sont ramenés au bord du cadre (marge `pad`, `out: true`), jamais hors de la boîte.
 */
export function projectPoints(points: LatLon[], w: number, h: number, pad = 16): { x: number; y: number; out: boolean }[] {
  if (!points.length) return [];
  const core = corePoints(points);
  const k = Math.cos(rad(core.reduce((s, p) => s + p.lat, 0) / core.length));
  const px = (p: LatLon) => p.lon * k;
  const xs = core.map(px), ys = core.map((p) => -p.lat);
  const [x0, x1, y0, y1] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
  const s = Math.min((w - 2 * pad) / (x1 - x0 || 1e-9), (h - 2 * pad) / (y1 - y0 || 1e-9));
  const cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  const clamp = (v: number, max: number) => Math.min(max - pad, Math.max(pad, v));
  return points.map((p) => {
    const x = w / 2 + (px(p) - cx) * s, y = h / 2 + (-p.lat - cy) * s;
    const [cx2, cy2] = [clamp(x, w), clamp(y, h)];
    return { x: cx2, y: cy2, out: cx2 !== x || cy2 !== y };
  });
}
