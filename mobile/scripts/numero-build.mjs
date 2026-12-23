// Numéro du prochain build iPhone : le plus grand déjà reçu par Apple, plus un. Le numéro du run GitHub comptait aussi les essais, les échecs
// et les annulations (22, 27, 31, 33…). Usage : node numero-build.mjs <clé .p8>, avec ASC_KEY_ID et ASC_ISSUER_ID.
import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';

const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const head = `${b64({ alg: 'ES256', kid, typ: 'JWT' })}.${b64({ iss, iat: now, exp: now + 300, aud: 'appstoreconnect-v1' })}`;
const jwt = `${head}.${sign('sha256', Buffer.from(head), { key: createPrivateKey(readFileSync(process.argv[2])), dsaEncoding: 'ieee-p1363' }).toString('base64url')}`;
const get = async (path) => {
  const r = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, { headers: { authorization: `Bearer ${jwt}` } });
  if (!r.ok) throw new Error(`App Store Connect ${r.status} sur ${path.split('?')[0]}`);
  return (await r.json()).data;
};

const [app] = await get('apps?filter[bundleId]=coffee.wheres.app');
if (!app) throw new Error('App coffee.wheres.app introuvable avec cette clé');
const builds = await get(`builds?filter[app]=${app.id}&sort=-uploadedDate&limit=200&fields[builds]=version`);
console.log(Math.max(0, ...builds.map((b) => Number(b.attributes.version) || 0)) + 1);
