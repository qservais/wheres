// Le feuillet d'identité du passeport : ce que lisent la page « Mon document » et l'app. Titulaire seul.
import type { SessionUser } from '../auth/auth';
import type { loadPassport } from './passport';

/** Ligne « lisible par machine », décorative, au format réel NOM<<PRÉNOMS, depuis le nom complet du compte (page privée). */
const mrzPart = (s: string) => s.normalize('NFD').replace(/[-']/g, ' ').replace(/[^A-Za-z ]/g, '').trim().toUpperCase().split(/\s+/).filter(Boolean).join('<');
const fnv = (str: string) => { let h = 2166136261; for (const ch of str) h = Math.imul(h ^ ch.charCodeAt(0), 16777619) >>> 0; return h; };

export function passportDocument(me: Pick<SessionUser, 'id' | 'name' | 'publicName'>, history: Awaited<ReturnType<typeof loadPassport>>['history']) {
  const holder = (me.name || me.publicName || '').trim();
  const [given = '', ...rest] = holder.split(/\s+/), surname = rest.join(' ');
  const visitsByCity = new Map<string, number>();
  for (const v of history) visitsByCity.set(v.cityName, (visitsByCity.get(v.cityName) ?? 0) + 1);
  // N° de membre : empreinte stable de l'id, qui ne permet pas de le retrouver.
  const memberNo = String(fnv(`membre:${me.id}`) % 1e8).padStart(8, '0').replace(/^(\d{4})/, '$1 ');
  return {
    holder, given, surname, memberNo, homeCity: [...visitsByCity].sort((a, b) => b[1] - a[1])[0]?.[0],
    mrz: [`P<WOFFEE${rest.length ? `<${mrzPart(surname)}<<${mrzPart(given)}` : `<<${mrzPart(given)}`}`.slice(0, 44).padEnd(44, '<'), `${memberNo.replace(' ', '')}<`.padEnd(44, '<')],
  };
}
