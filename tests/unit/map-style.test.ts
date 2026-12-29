import { describe, expect, it } from 'vitest';
import embedded from '../../mobile/ios/App/App/Map/carte-style.json?raw';
// @ts-expect-error script sans types
import { iosStyle } from '../../scripts/map-style.mjs';
import { appStyle, cafeLayers, CLUSTER, paperStyle } from '../../src/lib/map-style';

describe('style de carte partagé avec l’app iPhone', () => {
  it('le JSON embarqué est à jour (node scripts/map-style.mjs)', () => {
    expect(embedded).toBe(`${JSON.stringify(iosStyle(), null, 1)}\n`);
  });
  it('l’app reçoit le fond du site, puis ses cafés, avec le même regroupement', () => {
    const s = appStyle();
    const same = <T extends { id: string }>(l: T[]) => l.filter((x) => x.id !== 'cluster-n');
    expect(same(s.layers)).toEqual(same([...paperStyle().layers, ...cafeLayers]));
    expect(s.layers.map((l) => l.id)).toEqual([...paperStyle().layers, ...cafeLayers].map((l) => l.id));
    expect(JSON.stringify(s.layers.find((l) => l.id === 'cluster-n'))).not.toContain('text-'); // aucune police du réseau pour les nombres
    expect(s.sources.omt).toEqual(paperStyle().sources.omt);
    expect(s.sources.cafes).toMatchObject(CLUSTER);
  });
  it('l’app garde le fond et les regroupements du site, et plante ses épingles', () => {
    const s = iosStyle(), fond = paperStyle().layers;
    expect(s.layers.slice(0, fond.length)).toEqual(fond);
    expect(s.layers.slice(fond.length).map((l: { id: string }) => l.id)).toEqual(['clusters', 'cluster-n', 'points']);
    expect(s.sources.cafes).toMatchObject(CLUSTER);
  });
});
