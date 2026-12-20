import { describe, expect, it } from 'vitest';
import { haversineMeters } from '../../src/lib/geo';

describe('haversineMeters', () => {
  it('Place Saint-Lambert → gare des Guillemins ≈ 2 390 m', () => {
    const d = haversineMeters({ lat: 50.6455, lon: 5.5734 }, { lat: 50.6245, lon: 5.5668 });
    expect(Math.abs(d - 2390)).toBeLessThanOrEqual(30);
  });
  it('distance nulle sur un même point', () => {
    expect(haversineMeters({ lat: 50.6, lon: 5.5 }, { lat: 50.6, lon: 5.5 })).toBe(0);
  });
});
