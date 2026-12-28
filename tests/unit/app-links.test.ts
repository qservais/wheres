import { describe, expect, it } from 'vitest';
import { appLinks } from '../../src/lib/app-links';

const AASA = '/.well-known/apple-app-site-association';
const ASSETLINKS = '/.well-known/assetlinks.json';

describe('liens universels', () => {
  it('iOS : tout le site, lien magique compris, sauf /api/ et la désinscription du récap', async () => {
    const res = appLinks(AASA, { APPLE_TEAM_ID: 'ABCDE12345' })!;
    expect(res.status).toBe(200);
    expect(res.headers.get('content-type')).toContain('application/json');
    expect(await res.json()).toEqual({
      applinks: {
        details: [{
          appIDs: ['ABCDE12345.coffee.wheres.app'],
          components: [{ '/': '/api/auth/magic-link/verify*' }, { '/': '/api/*', exclude: true }, { '/': '/??/desabonnement*', exclude: true }, { '/': '/*' }],
        }],
      },
    });
  });

  it('Android : une ou plusieurs empreintes séparées par des virgules', async () => {
    const res = appLinks(ASSETLINKS, { ANDROID_CERT_SHA256: 'AA:BB, CC:DD,' })!;
    expect(res.status).toBe(200);
    expect(res.headers.get('content-type')).toContain('application/json');
    expect(await res.json()).toEqual([{
      relation: ['delegate_permission/common.handle_all_urls'],
      target: { namespace: 'android_app', package_name: 'coffee.wheres.app', sha256_cert_fingerprints: ['AA:BB', 'CC:DD'] },
    }]);
  });

  it('404 tant que la variable manque', () => {
    expect(appLinks(AASA, { ANDROID_CERT_SHA256: 'AA:BB' })!.status).toBe(404);
    expect(appLinks(ASSETLINKS, { APPLE_TEAM_ID: 'ABCDE12345' })!.status).toBe(404);
    expect(appLinks(ASSETLINKS, { ANDROID_CERT_SHA256: ' , ' })!.status).toBe(404);
  });

  it('les autres chemins passent au routage', () => {
    expect(appLinks('/fr/', { APPLE_TEAM_ID: 'ABCDE12345', ANDROID_CERT_SHA256: 'AA:BB' })).toBeNull();
    expect(appLinks('/.well-known/assetlinks.json/', { ANDROID_CERT_SHA256: 'AA:BB' })).toBeNull();
  });
});
