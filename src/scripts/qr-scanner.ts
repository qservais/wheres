// Scanner de QR intégré au passeport (Check-in V2, § 2), adapté de src/mobile-qr-scanner.mjs du kit.
// Ne consigne rien : il mène seulement à la fiche du café avec ?scan=1, où la feuille « Mon passage ici »
// envoie le POST /api/visits habituel (seule source de succès). Démarré par un appui explicite, arrêté à la sortie.

const PROD = 'https://wheres.coffee';
// Même forme que les QR imprimés (scripts/ops/qr-cafe.ts) : /<lang>/<pays>/<ville>/<slug>/?scan=1.
const CAFE_PATH = /^\/[a-z]{2}\/[a-z0-9-]+\/[a-z0-9-]+\/[a-z0-9-]+\/$/;

/** Chemin interne de la fiche café (avec ?scan=1) si le QR est bien un code Where's Coffee?, sinon null. */
export function parseCheckInURL(raw: string, here?: string): string | null {
  try {
    const u = new URL(raw);
    const okOrigin = u.origin === PROD || (here !== undefined && u.origin === here);
    if (!okOrigin || u.username || u.password || u.hash || u.search !== '?scan=1' || !CAFE_PATH.test(u.pathname)) return null;
    if (u.origin === PROD && u.protocol !== 'https:') return null;
    return `${u.pathname}?scan=1`; // relatif : on ne quitte jamais l'origine courante
  } catch { return null; }
}

type Decode = (source: CanvasImageSource) => Promise<string[]>;
type JsQR = (data: Uint8ClampedArray, w: number, h: number, o?: { inversionAttempts?: 'attemptBoth' }) => { data: string } | null;

export function createJsQRDecoder(jsQR: JsQR, maxDimension = 720): Decode {
  const canvas = document.createElement('canvas');
  const ctx = canvas.getContext('2d', { willReadFrequently: true });
  if (!ctx) throw new Error('Canvas indisponible');
  return async (source: any) => {
    const w = source.videoWidth || source.naturalWidth || source.width;
    const h = source.videoHeight || source.naturalHeight || source.height;
    if (!w || !h) return [];
    const scale = Math.min(1, maxDimension / Math.max(w, h));
    canvas.width = Math.max(1, Math.round(w * scale));
    canvas.height = Math.max(1, Math.round(h * scale));
    ctx.drawImage(source, 0, 0, canvas.width, canvas.height);
    const px = ctx.getImageData(0, 0, canvas.width, canvas.height);
    const r = jsQR(px.data, px.width, px.height, { inversionAttempts: 'attemptBoth' });
    return r?.data ? [r.data] : [];
  };
}

export type ScanStatus = 'camera-unavailable' | 'requesting-permission' | 'scanning' | 'permission-denied' | 'camera-error'
  | 'not-wheres-coffee' | 'no-code' | 'decoding-image' | 'decoder-error' | 'detected';

interface Options {
  video: HTMLVideoElement | any;
  /** Décodeur de secours (jsQR), chargé à la demande. */
  fallback: () => Promise<Decode>;
  onDetected: (path: string) => void;
  onStatus?: (s: ScanStatus) => void;
  parse?: (raw: string) => string | null;
  intervalMs?: number;
  env?: any;
}

export function createQRScanner({ video, fallback, onDetected, onStatus = () => {}, parse = (r) => parseCheckInURL(r), intervalMs = 180, env = globalThis }: Options) {
  let stream: MediaStream | null = null, timer: any = null, version = 0, running = false, decoder: Decode | null = null;
  const stopTracks = (s: MediaStream | null) => s?.getTracks?.().forEach((t) => t.stop());

  function stop() {
    version++; // tout résultat tardif (permission, décodage) est ignoré
    running = false;
    if (timer !== null) env.clearTimeout(timer);
    timer = null;
    stopTracks(stream); stream = null;
    video.pause?.(); video.srcObject = null;
  }

  async function getDecoder(): Promise<Decode> {
    if (decoder) return decoder;
    const Native = env.BarcodeDetector;
    if (typeof Native === 'function') {
      try {
        if ((await Native.getSupportedFormats()).includes('qr_code')) {
          const det = new Native({ formats: ['qr_code'] });
          return (decoder = async (src) => {
            try { return (await det.detect(src)).map((x: any) => x.rawValue); }
            catch { return (await fallback())(src); }
          });
        }
      } catch { /* pas de détecteur natif : jsQR */ }
    }
    return (decoder = await fallback());
  }

  function handle(codes: string[], tag: number) {
    if (tag !== version) return false;
    const path = codes.map(parse).find(Boolean);
    if (!path) { if (codes.length) onStatus('not-wheres-coffee'); return false; }
    stop(); // pistes et minuteries coupées avant de quitter la page
    onStatus('detected');
    onDetected(path);
    return true;
  }

  async function frame(tag: number) {
    if (tag !== version || !running) return;
    try {
      if (video.readyState >= 2 && video.videoWidth) {
        const codes = await decoder!(video);
        if (tag !== version) return;
        if (handle(codes, tag)) return;
      }
    } catch {
      if (tag !== version) return;
      stop(); onStatus('decoder-error'); return;
    }
    if (tag === version && running) timer = env.setTimeout(() => frame(tag), intervalMs);
  }

  async function start() {
    stop(); const tag = version;
    if (!env.isSecureContext || !env.navigator?.mediaDevices?.getUserMedia) { onStatus('camera-unavailable'); return false; }
    onStatus('requesting-permission');
    try {
      const opened: MediaStream = await env.navigator.mediaDevices.getUserMedia({ audio: false, video: { facingMode: { ideal: 'environment' } } });
      if (tag !== version) { stopTracks(opened); return false; }
      stream = opened;
      video.muted = true; video.autoplay = true; video.playsInline = true; video.srcObject = stream;
      await getDecoder();
      await video.play();
      if (tag !== version) return false;
      running = true; onStatus('scanning'); frame(tag); return true;
    } catch (err: any) {
      if (tag !== version) return false;
      stop(); onStatus(err?.name === 'NotAllowedError' || err?.name === 'SecurityError' ? 'permission-denied' : 'camera-error'); return false;
    }
  }

  async function scanImage(img: CanvasImageSource) {
    stop(); const tag = version;
    onStatus('decoding-image');
    try {
      const codes = await (await getDecoder())(img);
      if (tag !== version) return false;
      if (handle(codes, tag)) return true;
      if (!codes.length) onStatus('no-code');
      return false;
    } catch { if (tag === version) onStatus('decoder-error'); return false; }
  }

  return { start, stop, scanImage, get running() { return running; } };
}
