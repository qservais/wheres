import { describe, expect, it } from 'vitest';
import { corePoints, haversineMeters, projectPoints } from '../../src/lib/geo';

describe('haversineMeters', () => {
  it('Place Saint-Lambert → gare des Guillemins ≈ 2 390 m', () => {
    const d = haversineMeters({ lat: 50.6455, lon: 5.5734 }, { lat: 50.6245, lon: 5.5668 });
    expect(Math.abs(d - 2390)).toBeLessThanOrEqual(30);
  });
  it('distance nulle sur un même point', () => {
    expect(haversineMeters({ lat: 50.6, lon: 5.5 }, { lat: 50.6, lon: 5.5 })).toBe(0);
  });
});

describe('corePoints', () => {
  it('écarte les points excentrés au-delà du 80ᵉ centile', () => {
    const centre = Array.from({ length: 8 }, (_, i) => ({ lat: 50.64 + i * 0.001, lon: 5.57 }));
    const loin = [{ lat: 50.9, lon: 5.9 }, { lat: 50.3, lon: 5.2 }];
    const core = corePoints([...centre, ...loin]);
    expect(core).toHaveLength(8);
    expect(core).not.toContainEqual(loin[0]);
  });
  it('garde tout sous 3 points', () => {
    expect(corePoints([{ lat: 1, lon: 1 }, { lat: 9, lon: 9 }])).toHaveLength(2);
  });
});

describe('projectPoints', () => {
  const W = 360, H = 220;
  const pts = [
    { lat: 50.6455, lon: 5.5734 }, { lat: 50.6245, lon: 5.5668 }, { lat: 50.6410, lon: 5.5800 },
    { lat: 50.6380, lon: 5.5600 }, { lat: 50.6330, lon: 5.5750 }, { lat: 50.9, lon: 5.9 }, { lat: 50.3, lon: 5.2 },
  ];
  const xy = projectPoints(pts, W, H);
  it('garde tous les points dans la viewBox, excentrés compris', () => {
    for (const p of xy) {
      expect(p.x).toBeGreaterThanOrEqual(0); expect(p.x).toBeLessThanOrEqual(W);
      expect(p.y).toBeGreaterThanOrEqual(0); expect(p.y).toBeLessThanOrEqual(H);
    }
  });
  it('conserve l’ordre est-ouest et nord-sud', () => {
    for (let i = 0; i < pts.length; i++) for (let j = 0; j < pts.length; j++) {
      if (pts[i].lon < pts[j].lon) expect(xy[i].x).toBeLessThanOrEqual(xy[j].x);
      if (pts[i].lat > pts[j].lat) expect(xy[i].y).toBeLessThanOrEqual(xy[j].y);
    }
    // strict au cœur : Saint-Lambert (nord) au-dessus des Guillemins, l'est à droite de l'ouest
    expect(xy[0].y).toBeLessThan(xy[1].y);
    expect(xy[3].x).toBeLessThan(xy[2].x);
  });
  it('marque les excentrés ramenés au bord', () => {
    expect(xy.slice(5).every((p) => p.out)).toBe(true);
    expect(xy.slice(0, 5).some((p) => p.out)).toBe(false);
  });
});
