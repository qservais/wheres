import { describe, expect, it } from 'vitest';
import { type AdmissibleVisit, isoWeek, localParts, type SecretFacts, secretEligibility } from '../../src/domain/secret-stickers';
import { SCC, SECRET_STICKERS, type SecretId } from '../../src/secret/scc/catalog';
import { SECRET_I18N } from '../../src/secret/scc/i18n';
import { secretSvg } from '../../src/secret/scc/svgs';

const at = (iso: string) => new Date(iso);
/** Visite confirmée ; `time` = heure locale de Bruxelles en hiver (UTC+1), ou null (heure inconnue). */
const v = (cafeId: string, visitedOn: string, o: { cityId?: string; quartier?: string | null; time?: string | null } = {}): AdmissibleVisit => {
  const t = o.time === undefined ? '12:00:00' : o.time;
  const confirmedAt = t === null ? null : at(`${visitedOn}T${t}+01:00`);
  return { cafeId, cityId: o.cityId ?? 'liege', quartier: o.quartier ?? null, visitedOn, confirmedAt, createdAt: confirmedAt ?? at(`${visitedOn}T22:00:00Z`) };
};
const facts = (p: Partial<SecretFacts>): SecretFacts => ({ visits: [], favoriteFirstAdds: [], reviewedCafes: 0, activeDays: [], classicAwards: [], today: '2026-12-21', ...p });
const has = (p: Partial<SecretFacts>, id: string) => secretEligibility(facts(p)).has(id as never);
const days = (start: string, n: number) => Array.from({ length: n }, (_, i) => new Date(Date.parse(`${start}T00:00:00Z`) + i * 86_400_000).toISOString().slice(0, 10));

describe('Secret Coffee Club : prédicats', () => {
  it('aucune donnée → aucun secret', () => expect(secretEligibility(facts({})).size).toBe(0));

  it('Mon QG : 4 dates → non, 5 → oui ; 5 cafés différents → non', () => {
    expect(has({ visits: days('2026-11-01', 4).map((d) => v('a', d)) }, SCC.monQg)).toBe(false);
    expect(has({ visits: days('2026-11-01', 5).map((d) => v('a', d)) }, SCC.monQg)).toBe(true);
    expect(has({ visits: days('2026-11-01', 6).map((d) => v('a', d)) }, SCC.monQg)).toBe(true);
    expect(has({ visits: days('2026-11-01', 5).map((d, i) => v(`c${i}`, d)) }, SCC.monQg)).toBe(false);
  });

  it('Toujours là : 7 jours distincts dans les 30 derniers ; doublons et jours hors fenêtre ignorés', () => {
    expect(has({ activeDays: ['2026-12-21', '2026-12-21', '2026-12-21', ...days('2026-12-15', 5)] }, SCC.toujoursLa)).toBe(false); // 6 distincts
    expect(has({ activeDays: days('2026-12-15', 7) }, SCC.toujoursLa)).toBe(true);
    expect(has({ activeDays: ['2026-11-21', ...days('2026-12-16', 6)] }, SCC.toujoursLa)).toBe(false); // 21/11 = 31e jour
    expect(has({ activeDays: ['2026-11-22', ...days('2026-12-16', 6)] }, SCC.toujoursLa)).toBe(true); // 22/11 = 30e jour, inclus
  });

  it('Le revenant : 29 jours → non, 30 → oui, une seule visite → non', () => {
    expect(has({ visits: [v('a', '2026-11-01')] }, SCC.revenant)).toBe(false);
    expect(has({ visits: [v('a', '2026-11-01'), v('b', '2026-11-30')] }, SCC.revenant)).toBe(false);
    expect(has({ visits: [v('a', '2026-11-01'), v('b', '2026-12-01')] }, SCC.revenant)).toBe(true);
  });

  it('Avant la ville : strictement avant 09:30 sur 3 dates ; 09:30 pile, heure inconnue ou même date → non', () => {
    const d = days('2026-12-01', 3);
    expect(has({ visits: d.map((x) => v('a', x, { time: '09:29:59' })) }, SCC.avantLaVille)).toBe(true);
    expect(has({ visits: d.map((x, i) => v('a', x, { time: i === 2 ? '09:30:00' : '08:00:00' })) }, SCC.avantLaVille)).toBe(false);
    expect(has({ visits: d.map((x) => v('a', x, { time: null })) }, SCC.avantLaVille)).toBe(false);
    expect(has({ visits: ['b', 'c', 'd'].map((c) => v(c, '2026-12-01', { time: '08:00:00' })) }, SCC.avantLaVille)).toBe(false);
  });

  it('heure d’été : 07:20 UTC en juillet = 09:20 à Bruxelles', () => {
    const summer = days('2026-07-01', 3).map((d) => ({ ...v('a', d), confirmedAt: at(`${d}T07:20:00Z`) }));
    expect(has({ visits: summer }, SCC.avantLaVille)).toBe(true);
    expect(localParts(at('2026-07-01T07:40:00Z')).seconds).toBe(9 * 3600 + 40 * 60);
    expect(localParts(at('2026-12-01T08:40:00Z')).seconds).toBe(9 * 3600 + 40 * 60);
  });

  it('Dernier rayon : strictement après 17:00 sur 2 dates', () => {
    expect(has({ visits: [v('a', '2026-12-01', { time: '17:00:00' }), v('a', '2026-12-02', { time: '17:30:00' })] }, SCC.dernierRayon)).toBe(false);
    expect(has({ visits: [v('a', '2026-12-01', { time: '17:00:01' }), v('a', '2026-12-02', { time: '18:00:00' })] }, SCC.dernierRayon)).toBe(true);
  });

  it('Zigzag : 3 quartiers la même semaine ISO ; quartier inconnu ignoré ; même libellé dans 2 villes = 2 quartiers', () => {
    expect(isoWeek('2026-12-21')).toBe(isoWeek('2026-12-27')); // lundi → dimanche
    expect(isoWeek('2026-12-27')).not.toBe(isoWeek('2026-12-28'));
    expect(isoWeek('2027-01-01')).toBe(isoWeek('2026-12-28')); // semaine 53 de 2026
    const week = [v('a', '2026-12-21', { quartier: 'Centre' }), v('b', '2026-12-23', { quartier: 'Outremeuse' })];
    expect(has({ visits: [...week, v('c', '2026-12-27', { quartier: 'Guillemins' })] }, SCC.zigzag)).toBe(true);
    expect(has({ visits: [...week, v('c', '2026-12-28', { quartier: 'Guillemins' })] }, SCC.zigzag)).toBe(false);
    expect(has({ visits: [...week, v('c', '2026-12-24', { quartier: null })] }, SCC.zigzag)).toBe(false);
    expect(has({ visits: [...week, v('c', '2026-12-24', { quartier: 'Centre', cityId: 'namur' })] }, SCC.zigzag)).toBe(true);
  });

  it('Hors de ma bulle : 2 villes à 6 jours d’écart → oui, 7 → non', () => {
    expect(has({ visits: [v('a', '2026-12-01'), v('b', '2026-12-07', { cityId: 'namur' })] }, SCC.horsDeMaBulle)).toBe(true);
    expect(has({ visits: [v('a', '2026-12-01'), v('b', '2026-12-08', { cityId: 'namur' })] }, SCC.horsDeMaBulle)).toBe(false);
  });

  it('Coché ! : ajout avant la première visite, 3 cafés ; ajout après visite ou café jamais visité → non', () => {
    const vs = ['a', 'b', 'c'].map((c, i) => v(c, `2026-12-0${i + 2}`));
    const before = ['a', 'b', 'c'].map((cafeId) => ({ cafeId, firstAddedAt: at('2026-12-01T10:00:00Z') }));
    expect(has({ visits: vs, favoriteFirstAdds: before }, SCC.coche)).toBe(true);
    expect(has({ visits: vs, favoriteFirstAdds: [...before.slice(0, 2), { cafeId: 'c', firstAddedAt: at('2026-12-10T10:00:00Z') }] }, SCC.coche)).toBe(false);
    expect(has({ visits: vs.slice(0, 2), favoriteFirstAdds: before }, SCC.coche)).toBe(false);
  });

  it('Routine ? Jamais. : 5 cafés sur 5 dates consécutifs ; café répété ou date partagée → non', () => {
    const d = days('2026-12-01', 5);
    expect(has({ visits: d.map((x, i) => v(`c${i}`, x)) }, SCC.routine)).toBe(true);
    expect(has({ visits: d.map((x, i) => v(i === 4 ? 'c0' : `c${i}`, x)) }, SCC.routine)).toBe(false);
    expect(has({ visits: d.map((x, i) => v(`c${i}`, i === 4 ? d[3] : x, { time: `1${i}:00:00` })) }, SCC.routine)).toBe(false);
  });

  it('Le mot juste : 2 cafés avec avis → non, 3 → oui', () => {
    expect(has({ reviewedCafes: 2 }, SCC.motJuste)).toBe(false);
    expect(has({ reviewedCafes: 3 }, SCC.motJuste)).toBe(true);
  });

  it('Dimanche Club : 3 dimanches distincts ; samedis → non', () => {
    expect(has({ visits: ['2026-12-06', '2026-12-13'].map((d) => v('a', d)) }, SCC.dimancheClub)).toBe(false);
    expect(has({ visits: ['2026-12-06', '2026-12-13', '2026-12-20'].map((d) => v('a', d)) }, SCC.dimancheClub)).toBe(true);
    expect(has({ visits: ['2026-12-05', '2026-12-12', '2026-12-19'].map((d) => v('a', d)) }, SCC.dimancheClub)).toBe(false);
  });

  it('Ping Pong : A,B,A,B sur 4 dates → oui ; A,B,C,A ou dates partagées → non', () => {
    const d = days('2026-12-01', 4);
    expect(has({ visits: ['a', 'b', 'a', 'b'].map((c, i) => v(c, d[i])) }, SCC.pingPong)).toBe(true);
    expect(has({ visits: ['a', 'b', 'c', 'a'].map((c, i) => v(c, d[i])) }, SCC.pingPong)).toBe(false);
    expect(has({ visits: ['a', 'b', 'a', 'b'].map((c, i) => v(c, d[i < 2 ? 0 : 2], { time: `1${i}:00:00` })) }, SCC.pingPong)).toBe(false);
  });

  it('Double escale : 2 cafés le même jour → oui ; jours différents → non', () => {
    expect(has({ visits: [v('a', '2026-12-01'), v('b', '2026-12-01')] }, SCC.doubleEscale)).toBe(true);
    expect(has({ visits: [v('a', '2026-12-01'), v('b', '2026-12-02')] }, SCC.doubleEscale)).toBe(false);
  });

  it('Jackpot ! : 2 classiques du même événement, hors stickers de départ ; événements séparés → non', () => {
    const t = at('2026-12-01T10:00:00Z');
    expect(has({ classicAwards: [{ badgeId: 'jy-retourne', awardedAt: t }, { badgeId: 'weekend-cafe', awardedAt: t }] }, SCC.jackpot)).toBe(true);
    expect(has({ classicAwards: [{ badgeId: 'first-sip', awardedAt: t }, { badgeId: 'premier-tampon', awardedAt: t }] }, SCC.jackpot)).toBe(false);
    expect(has({ classicAwards: [{ badgeId: 'jy-retourne', awardedAt: t }, { badgeId: 'weekend-cafe', awardedAt: at('2026-12-02T10:00:00Z') }] }, SCC.jackpot)).toBe(false);
  });
});

describe('Secret Coffee Club : catalogue privé', () => {
  // Tests exécutés dans workerd (pas de fs) : les fichiers sont lus par Vite au chargement.
  const svgs = import.meta.glob('../../src/secret/scc/**/*.svg', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;
  const pub = import.meta.glob('../../public/**/*.{svg,json,js,txt,html,xml,webmanifest}', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;

  it('14 SVG FR + 14 internationaux, sans script, sans ressource externe, sans bitmap', () => {
    expect(Object.keys(svgs)).toHaveLength(28);
    for (const id of Object.keys(SECRET_STICKERS)) expect(secretSvg(id as SecretId, 'en')).toBe(svgs[`../../src/secret/scc/intl/${id}.svg`]);
    for (const id of Object.keys(SECRET_STICKERS)) expect(secretSvg(id as SecretId, 'fr')).toBe(svgs[`../../src/secret/scc/${id}.svg`]);
    expect(Object.keys(SECRET_STICKERS)).toHaveLength(14);
    for (const svg of Object.values(svgs)) {
      expect(svg).not.toMatch(/<script|<foreignObject|<image|href\s*=\s*["']?(https?:|data:|\/\/)|\son[a-z]+\s*=|@import|url\((?!#)/i); // url(#id) : référence interne (clip-path), pas une ressource
    }
  });

  it('rien du catalogue dans public/', () => {
    const all = Object.values(pub).join('\n');
    expect(all.length).toBeGreaterThan(1000);
    for (const s of Object.values(SECRET_STICKERS)) expect(all).not.toContain(s.message);
    for (const { label, explanation } of Object.values(SECRET_I18N)) for (const x of [...Object.values(label), ...Object.values(explanation)]) {
      if (x.length > 8) expect(all, x).not.toContain(x); // noms courts (« Zigzag ») trop communs pour être une preuve
    }
    expect(all).not.toMatch(/scc_\d\d_/);
  });
});
