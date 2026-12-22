// Quête de la semaine : un seul gabarit par semaine ISO, tiré du numéro de semaine parmi ceux que le membre peut réellement accomplir.
// Rien n'est stocké : la quête se déduit du guide et du passeport tel qu'il était lundi. Seule la prime s'écrit, une fois (clé quest:<semaine>).
// Aucun gabarit ne reprend un motif de sticker secret (src/secret) : ni jour, ni heure, ni enchaînement, ni nombre de cafés par jour.
// shortcut: recalculée à chaque lecture, un café publié en cours de semaine peut la changer ; stocker le tirage du lundi si cela gêne un jour.
import { and, eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, visits, woffeeLedger } from '../db/schema';
import { BADGE_RULES } from './badges';
import { isNew } from './cafe-badges';
import { isoWeek, localParts, todayInBrussels } from './secret-stickers';
import { confirmedDay, monday } from './streak';
import { credit, WOFFEE_RULES } from './woffees';

export interface QuestCafe { id: string; quartier: string | null; tags: string[]; isNew: boolean }
export interface Quest {
  kind: 'new' | 'quartier' | 'envie' | 'nouveau' | 'retour';
  label: string; href: string; cta: string;
  /** Les cafés qui comptent : une visite confirmée dans l'un d'eux, cette semaine, réussit la quête. */
  cafeIds: Set<string>;
}

const hash = (s: string) => { let h = 0x811c9dc5; for (const c of s) h = Math.imul(h ^ c.codePointAt(0)!, 0x01000193); return h >>> 0; }; // FNV-1a
/** Tirage de la semaine : le candidat de plus petit hachage, donc indépendant de l'ordre et presque insensible à l'arrivée d'un autre candidat. */
const pick = <T>(week: string, xs: T[], key: (x: T) => string) =>
  xs.map((x) => [hash(`${week}:${key(x)}`), x] as const).sort((a, b) => a[0] - b[0])[0]?.[1];

/**
 * Quête de la semaine `week` (clé isoWeek) pour un membre. `open` : cafés ouverts du guide ; `known` : cafés déjà à son passeport lundi.
 * Toujours faisable : chaque gabarit n'est candidat que si au moins un café y répond. Rien au passeport : un café jamais visité, tout simplement.
 */
export function questFor(week: string, open: QuestCafe[], known: Set<string>): Quest | null {
  const fresh = open.filter((c) => !known.has(c.id)), back = open.filter((c) => known.has(c.id));
  const quest = (kind: Quest['kind'], label: string, list: QuestCafe[], filter?: Record<string, string>): Quest => ({
    kind, label, cafeIds: new Set(list.map((c) => c.id)),
    ...(filter ? { href: `/fr/explore/?${new URLSearchParams({ ...filter, nonvisites: '1' })}`, cta: 'Voir les cafés qui comptent' } : { href: '/fr/explore/', cta: 'Explorer' }),
  });
  const options: Quest[] = [];
  if (fresh.length) options.push(quest('new', 'Tamponne un café où tu n’es jamais allé.', fresh, {}));
  if (!back.length) return options[0] ?? null;
  options.push({ ...quest('retour', 'Retourne dans un café de ton passeport.', back), href: '/fr/passport/journal/?vue=cafes', cta: 'Voir mes cafés' });
  // Un quartier où le membre n'a encore aucun café.
  const q = pick(week, [...new Set(fresh.flatMap((c) => c.quartier ?? []))].filter((x) => !back.some((c) => c.quartier === x)), (x) => x);
  if (q) options.push(quest('quartier', `Tamponne un café du quartier ${q}, où tu n’as encore aucun tampon.`, fresh.filter((c) => c.quartier === q), { q }));
  // Une envie (thèmes publics de BADGE_RULES) avec au moins une adresse jamais visitée.
  const tag = pick(week, Object.keys(BADGE_RULES.themes).filter((t) => fresh.some((c) => c.tags.includes(t))), (t) => t);
  if (tag) options.push(quest('envie', `Tamponne une adresse « ${BADGE_RULES.themes[tag]} » où tu n’es jamais allé.`, fresh.filter((c) => c.tags.includes(tag)), { tag }));
  const news = fresh.filter((c) => c.isNew);
  if (news.length) options.push(quest('nouveau', 'Tamponne un des cafés « Nouveau ! » du guide.', news));
  return pick(week, options, (o) => o.kind)!;
}

/**
 * Quête de la semaine du membre et son état. `award` (après une visite confirmée) verse la prime si elle est réussie, une seule fois par semaine.
 * done : prime inscrite au journal (elle reste acquise même si la visite est supprimée ensuite).
 */
export async function loadQuest(db: Db, userId: string, now = new Date(), { award = false } = {}) {
  const today = todayInBrussels(now), from = monday(today), ref = `quest:${isoWeek(today)}`;
  const [open, mine, paid] = await Promise.all([
    db.select({ id: cafes.id, quartier: cafes.quartier, tags: cafes.tags, guidePublishedAt: cafes.guidePublishedAt }).from(cafes)
      .innerJoin(cities, eq(cities.id, cafes.cityId)).where(and(eq(cafes.status, 'published'), eq(cities.status, 'published'))),
    db.select({ cafeId: visits.cafeId, visitedOn: visits.visitedOn, confirmation: visits.confirmation, confirmedAt: visits.confirmedAt, createdAt: visits.createdAt })
      .from(visits).where(eq(visits.userId, userId)),
    db.select({ id: woffeeLedger.id }).from(woffeeLedger).where(and(eq(woffeeLedger.userId, userId), eq(woffeeLedger.reason, 'quest'), eq(woffeeLedger.ref, ref))).get(),
  ]);
  // Passeport de lundi : ce qui a été consigné depuis ne change pas la quête en cours de semaine.
  const known = new Set(mine.filter((v) => localParts(v.createdAt).day < from).map((v) => v.cafeId));
  const weekStart = new Date(`${from}T00:00:00Z`);
  const quest = questFor(isoWeek(today), open.map((c) => ({ ...c, isNew: isNew(c.guidePublishedAt, weekStart) || isNew(c.guidePublishedAt, now) })), known);
  if (!quest) return null;
  const met = mine.some((v) => v.confirmation === 'confirmed' && monday(confirmedDay(v)) === from && quest.cafeIds.has(v.cafeId));
  const woffees = award && met ? await credit(db, userId, WOFFEE_RULES.quest, 'quest', ref) : 0;
  return { label: quest.label, href: quest.href, cta: quest.cta, done: !!paid || woffees > 0, woffees };
}
