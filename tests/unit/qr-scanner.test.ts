import { describe, expect, it } from 'vitest';
import { createQRScanner, parseCheckInURL } from '../../src/scripts/qr-scanner';

// Cas simulés du kit (tools/test-scanner.mjs) portés sur les vraies URLs imprimées. Caméra simulée, pas un test de téléphone.
const good = 'https://wheres.coffee/fr/belgique/liege/cafe-1/?scan=1';
const flush = () => new Promise((r) => setTimeout(r, 10));

describe('parseCheckInURL', () => {
  it('accepte le QR imprimé, chemin relatif', () => {
    expect(parseCheckInURL(good)).toBe('/fr/belgique/liege/cafe-1/?scan=1');
    expect(parseCheckInURL('http://localhost:4321/fr/belgique/liege/cafe-1/?scan=1', 'http://localhost:4321')).toBe('/fr/belgique/liege/cafe-1/?scan=1');
  });
  it.each([
    'https://evil.invalid/fr/belgique/liege/cafe-1/?scan=1',
    'https://wheres.coffee.evil.invalid/fr/belgique/liege/cafe-1/?scan=1',
    'http://wheres.coffee/fr/belgique/liege/cafe-1/?scan=1',
    'https://user@wheres.coffee/fr/belgique/liege/cafe-1/?scan=1',
    'https://wheres.coffee/fr/belgique/liege/cafe-1/',
    'https://wheres.coffee/fr/belgique/liege/cafe-1/?scan=1&next=https://evil.invalid',
    'https://wheres.coffee/fr/belgique/liege/cafe-1/?scan=1#x',
    'https://wheres.coffee/fr/belgique/liege/?scan=1',
    'https://wheres.coffee/fr/belgique/liege/cafe-1/extra/?scan=1',
    'https://wheres.coffee/fr/belgique/liege/cafe-1?scan=1',
    'http://localhost:4321/fr/belgique/liege/cafe-1/?scan=1',
    'javascript:alert(1)',
    'pas une url',
  ])('refuse %s', (url) => expect(parseCheckInURL(url)).toBeNull());
});

function rig(getUserMedia?: () => Promise<any>) {
  let stopped = 0;
  const stream = { getTracks: () => [{ stop: () => stopped++ }] };
  const video: any = { readyState: 4, videoWidth: 400, srcObject: null, play: async () => {}, pause() {} };
  const env = { isSecureContext: true, navigator: { mediaDevices: { getUserMedia: getUserMedia ?? (async () => stream) } }, setTimeout, clearTimeout };
  return { stream, video, env, stopped: () => stopped };
}

describe('createQRScanner', () => {
  it('une seule détection, pistes coupées avant de naviguer', async () => {
    const r = rig();
    const found: string[] = [], statuses: string[] = [];
    let tracksAtDetect = -1;
    const s = createQRScanner({ video: r.video, env: r.env, fallback: async () => async () => [good, good], onStatus: (x) => statuses.push(x), onDetected: (p) => { tracksAtDetect = r.stopped(); found.push(p); } });
    await s.start(); await flush();
    expect(found).toEqual(['/fr/belgique/liege/cafe-1/?scan=1']);
    expect(tracksAtDetect).toBe(1);
    expect(s.running).toBe(false);
    expect(r.video.srcObject).toBeNull();
    expect(statuses).toContain('detected');
  });

  it('un QR étranger informe sans naviguer', async () => {
    const r = rig();
    const statuses: string[] = [];
    const s = createQRScanner({ video: r.video, env: r.env, fallback: async () => async () => ['https://evil.invalid/'], onStatus: (x) => statuses.push(x), onDetected: () => expect.fail() });
    await s.start(); await flush();
    expect(statuses).toContain('not-wheres-coffee');
    s.stop();
    expect(r.stopped()).toBe(1);
  });

  it('permission refusée', async () => {
    const r = rig(async () => { throw Object.assign(new Error('deny'), { name: 'NotAllowedError' }); });
    const statuses: string[] = [];
    const s = createQRScanner({ video: r.video, env: r.env, fallback: async () => async () => [], onStatus: (x) => statuses.push(x), onDetected: () => expect.fail() });
    expect(await s.start()).toBe(false);
    expect(statuses).toContain('permission-denied');
  });

  it('hors HTTPS : caméra indisponible, sans demande', async () => {
    const r = rig(async () => expect.fail());
    const statuses: string[] = [];
    const s = createQRScanner({ video: r.video, env: { ...r.env, isSecureContext: false }, fallback: async () => async () => [], onStatus: (x) => statuses.push(x), onDetected: () => expect.fail() });
    expect(await s.start()).toBe(false);
    expect(statuses).toEqual(['camera-unavailable']);
  });

  it('fermeture pendant la demande : le flux tardif est coupé', async () => {
    let release!: (s: any) => void;
    const r = rig(() => new Promise((res) => (release = res)));
    const s = createQRScanner({ video: r.video, env: r.env, fallback: async () => async () => [good], onDetected: () => expect.fail() });
    const opening = s.start(); await flush();
    s.stop();
    release(r.stream);
    expect(await opening).toBe(false);
    expect(r.stopped()).toBe(1);
    expect(r.video.srcObject).toBeNull();
  });

  it('import photo : décodé, ou « aucun QR »', async () => {
    const r = rig();
    let codes = [good];
    const found: string[] = [], statuses: string[] = [];
    const s = createQRScanner({ video: r.video, env: r.env, fallback: async () => async () => codes, onStatus: (x) => statuses.push(x), onDetected: (p) => found.push(p) });
    expect(await s.scanImage({} as any)).toBe(true);
    codes = [];
    expect(await s.scanImage({} as any)).toBe(false);
    expect(found).toHaveLength(1);
    expect(statuses.at(-1)).toBe('no-code');
  });
});
