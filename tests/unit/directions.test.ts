import { describe, it, expect } from 'vitest';
import { directionsLinks } from '../../src/lib/directions';

describe('directionsLinks', () => {
  it('donne les 4 apps, dans l’ordre, en liens universels sans clé', () => {
    expect(directionsLinks(50.64, 5.57, 'The Cap').map((l) => [l.app, l.href])).toEqual([
      ['google', 'https://www.google.com/maps/dir/?api=1&destination=50.64,5.57'],
      ['apple', 'https://maps.apple.com/?daddr=50.64,5.57&q=The%20Cap'],
      ['waze', 'https://waze.com/ul?ll=50.64,5.57&navigate=yes'],
      ['citymapper', 'https://citymapper.com/directions?endcoord=50.64,5.57&endname=The%20Cap'],
    ]);
  });
});
