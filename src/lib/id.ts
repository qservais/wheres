// ULID (Crockford base32) : 10 caractères de temps (ms) + 16 caractères aléatoires, triable par date.
const B32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

export function ulid(time: number = Date.now()): string {
  let t = '';
  for (let i = 0, n = time; i < 10; i++, n = Math.floor(n / 32)) t = B32[n % 32] + t;
  const rnd = crypto.getRandomValues(new Uint8Array(16));
  let r = '';
  for (const b of rnd) r += B32[b % 32];
  return t + r;
}
