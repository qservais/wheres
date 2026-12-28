import { describe, expect, it } from 'vitest';
import embedded from '../../mobile/ios/App/App/Map/carte-style.json?raw';
import { appStyle, cafeLayers, CLUSTER, paperStyle } from '../../src/lib/map-style';

describe('style de carte partagé avec l’app iPhone', () => {
  it('le JSON embarqué est celui du site (node scripts/map-style.mjs)', () => {
    expect(embedded).toBe(`${JSON.stringify(appStyle(), null, 1)}\n`);
  });
  it('l’app reçoit le fond du site, puis ses cafés, avec le même regroupement', () => {
    const s = appStyle();
    expect(s.layers).toEqual([...paperStyle().layers, ...cafeLayers]);
    expect(s.sources.omt).toEqual(paperStyle().sources.omt);
    expect(s.sources.cafes).toMatchObject(CLUSTER);
  });
});
