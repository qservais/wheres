// Revue des propositions des Éclaireurs (commande : scripts/ops/contributions.ts ; écran : /gestion/contributions/ ; mode d'emploi : docs/eclaireurs.md).
// Une décision prépare d'abord son plan (avant, après, alertes), sans rien écrire. Appliquée, elle tient en une transaction : la fiche, le statut
// et le journal ensemble, seulement si la fiche vaut toujours ce que le membre a vu.
import { and, asc, count, desc, eq, gte, inArray, isNotNull, isNull, lt, max, ne, sql, type SQL } from 'drizzle-orm';
import type { BatchItem } from 'drizzle-orm/batch';
import type { Db } from '../db/client';
import { auditLog, cafeMedia, cafes, cities, contributionPrompts, contributions, countries, fieldSources, offers, openingExceptions, openingHours, redemptions, user } from '../db/schema';
import { ulid } from '../lib/id';
import { BADGE_RULES } from './badges';
import { logAudit, OPS_ACTOR } from './audit';
import { heldStill, isClaimed } from './claims';
import { todayInBrussels } from './secret-stickers';
import { ATTRIBUTES, awardEclaireurs, contributionMetrics, type Contribution, type ContributionStatus, ECLAIREUR_STICKERS, OPEN_STATUS, type Payload, payloadOf, probe, readPayload, readProbe, similarCafes } from './contributions';
import { OpsError, resolveCafe, statusWrites } from './cafe-ops';
import { cell, changedSince } from './ops/engine';

type Write = BatchItem<'sqlite'>;
/** Ajoute ou retire une seule valeur d'une liste de la fiche, sans relire ni réécrire les autres. */
function toggle(db: Db, cafeId: string, attribute: keyof typeof ATTRIBUTES, on: boolean, now: Date): Write {
  const { column, value } = ATTRIBUTES[attribute], col = sql.raw(column);
  return db.update(cafes).set({ updatedAt: now, [column]: on ? sql`json_insert(${col}, '$[#]', ${value})` : sql`(SELECT json_group_array(value) FROM json_each(cafes.${col}) WHERE value <> ${value})` }).where(eq(cafes.id, cafeId));
}
/** Source affichée quand la vérification n'a pas d'adresse web. */
const METHOD_URL = 'https://wheres.coffee/fr/methode/';
const webSource = (s: string) => (URL.canParse(s) && s.startsWith('http') ? s : METHOD_URL);
const DAYS = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const isOpen = (s: ContributionStatus) => (OPEN_STATUS as readonly string[]).includes(s);

async function find(db: Db, id: string): Promise<Contribution> {
  const c = await db.select().from(contributions).where(eq(contributions.id, id)).get();
  if (!c) throw new OpsError(`Proposition introuvable : ${id}`);
  return c;
}
const mustBeOpen = (c: Contribution) => { if (!isOpen(c.status)) throw new OpsError(`Proposition déjà traitée (${c.status}).`); };

/** Deux propositions disent-elles la même chose, ou parlent-elles de la même chose sans être d'accord ? */
function relation(a: Contribution, b: Contribution): 'same' | 'conflict' | null {
  if (a.kind !== b.kind || a.cafeId !== b.cafeId || a.kind === 'photo' || a.kind === 'other') return null;
  const [p, q] = [payloadOf(a), payloadOf(b)];
  const bare = ({ text: _, ...rest }: Payload & { text?: string }) => JSON.stringify(rest);
  if (p.kind === 'new_place' && q.kind === 'new_place') return simple(p.name) === simple(q.name) && simple(p.city) === simple(q.city) ? 'same' : null;
  if (p.kind === 'attribute' && q.kind === 'attribute' && p.attribute !== q.attribute) return null;
  if (p.kind === 'exception' && q.kind === 'exception' && p.date !== q.date) return null;
  if (p.kind === 'hours' && q.kind === 'hours') {
    const both = Object.keys(p.days).filter((d) => d in q.days);
    return !both.length ? null : both.every((d) => JSON.stringify(p.days[d]) === JSON.stringify(q.days[d])) ? 'same' : 'conflict';
  }
  return bare(p) === bare(q) ? 'same' : 'conflict';
}
const simple = (s: string) => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-z0-9]/g, '');

/** Valeur lisible d'une lecture de `probe`, ou d'une proposition. */
const slotsText = (s: [string, string][]) => (s.length ? s.map(([o, c]) => `${o}-${c}`).join(' et ') : 'fermé');
export function readable(p: Payload, raw: string | null): string {
  if (raw === null) return '(rien à comparer)';
  if (p.kind === 'hours') {
    const rows = JSON.parse(raw) as [number, string, string][];
    return Object.keys(p.days).map((d) => `${DAYS[+d]} : ${slotsText(rows.filter((r) => r[0] === +d).map((r) => [r[1], r[2]]))}`).join(' ; ');
  }
  if (p.kind === 'exception') {
    const rows = JSON.parse(raw) as [string, number, string, string][];
    return rows.length ? rows.map((r) => (r[1] ? 'fermé' : `${r[2]}-${r[3]}`)).join(' ; ') : 'rien de particulier';
  }
  if (p.kind === 'address') { const [a, cp, lat, lon] = JSON.parse(raw) as (string | number)[]; return `${a}${cp ? `, ${cp}` : ''} (${lat}, ${lon})`; }
  if (p.kind === 'attribute') return raw === 'yes' ? 'oui' : 'non';
  return raw;
}
export function proposed(p: Payload & { text?: string }): string {
  switch (p.kind) {
    case 'hours': return Object.entries(p.days).map(([d, s]) => `${DAYS[+d]} : ${s ? slotsText(s.map((x) => [x.opens, x.closes])) : 'faux, sans la bonne valeur'}`).join(' ; ');
    case 'exception': return `${p.date} : ${p.closed ? 'fermé' : `${p.opens}-${p.closes}`}`;
    case 'closure': return { temporary: `fermé pour un temps${p.from ? `, depuis le ${p.from}` : ''}${p.to ? `, jusqu'au ${p.to}` : ''}`, permanent: 'fermé pour de bon', reopened: 'rouvert' }[p.state];
    case 'address': return `${p.address}${p.postalCode ? `, ${p.postalCode}` : ''}${p.moved ? ' (déménagement)' : ''}`;
    case 'attribute': return `${p.attribute} : ${{ yes: 'oui', no: 'non', unknown: 'ne sait pas' }[p.value]}`;
    case 'photo': return p.use === 'gallery' ? `photo pour la galerie, crédit « ${p.credit} », accords donnés` : 'photo justificative privée';
    case 'new_place': return `${p.name}, ${p.city}${p.address ? `, ${p.address}` : ''}${p.link ? ` (${p.link})` : ''}`;
    case 'other': return p.text ?? '';
  }
}

// ── Lecture ──────────────────────────────────────────────────────────────────

/** File de revue, la plus ancienne d'abord, avec les propositions semblables ou contradictoires encore ouvertes. Aucun e-mail : `membre` est un identifiant. */
export async function listContributions(db: Db, f: { status?: string; kind?: string; cafe?: string; city?: string; limit?: number } = {}) {
  const cafe = f.cafe ? await resolveCafe(db, f.cafe) : null;
  const rows = await db.select({ c: contributions, cafe: cafes.slug, cafeName: cafes.name, city: cities.nameFr }).from(contributions).leftJoin(cafes, eq(cafes.id, contributions.cafeId)).leftJoin(cities, eq(cities.id, cafes.cityId)).where(and(
    f.status === 'all' ? undefined : f.status ? eq(contributions.status, f.status as ContributionStatus) : inArray(contributions.status, [...OPEN_STATUS]),
    f.kind ? eq(contributions.kind, f.kind as Contribution['kind']) : undefined, cafe ? eq(contributions.cafeId, cafe.id) : undefined,
    // Un nouveau café n'a pas encore de fiche : sa ville est celle que le membre a écrite.
    f.city ? sql`lower(coalesce(${cities.nameFr}, json_extract(${contributions.payload}, '$.city'))) = lower(${f.city})` : undefined,
  )).orderBy(f.limit ? desc(contributions.createdAt) : asc(contributions.createdAt)).limit(f.limit ?? -1);
  const open = rows.filter((r) => isOpen(r.c.status)).map((r) => r.c);
  const others = (c: Contribution, rel: 'same' | 'conflict') => open.filter((o) => o.id !== c.id && relation(c, o) === rel).map((o) => o.id);
  return rows.map(({ c, cafe, cafeName, city }) => ({
    id: c.id, recu: c.createdAt.toISOString(), statut: c.status, type: c.kind, cafe, nom: cafeName, ville: city, membre: c.userId, propose: proposed(payloadOf(c)), mot: payloadOf(c).text ?? null,
    avant: readable(payloadOf(c), c.before), photo: !!c.photoKey, semblables: isOpen(c.status) ? others(c, 'same') : [], contradictoires: isOpen(c.status) ? others(c, 'conflict') : [],
  }));
}

/** Fermetures temporaires acceptées dont la date de fin est passée, et dont la fiche dit encore « Temporairement fermé ». */
export async function toReopen(db: Db, today: string) {
  const rows = await db.select({ id: contributions.id, cafe: cafes.slug, payload: contributions.payload }).from(contributions).innerJoin(cafes, eq(cafes.id, contributions.cafeId))
    .where(and(eq(contributions.kind, 'closure'), eq(contributions.status, 'accepted'), eq(cafes.status, 'temp_closed')));
  return rows.filter((r) => typeof r.payload.to === 'string' && r.payload.to < today).map((r) => ({ cafe: r.cafe, fin: r.payload.to as string, contribution: r.id }));
}

/** Réponses aux questions des tickets, comptées par café et par sujet. Aucun membre nommé. */
export async function questionAnswers(db: Db) {
  const rows = await db.select({ cafe: cafes.slug, field: contributionPrompts.field, answer: contributionPrompts.answer, n: count(), last: max(contributionPrompts.askedAt) })
    .from(contributionPrompts).innerJoin(cafes, eq(cafes.id, contributionPrompts.cafeId)).where(inArray(contributionPrompts.answer, ['yes', 'no'])).groupBy(cafes.slug, contributionPrompts.field, contributionPrompts.answer);
  return [...Map.groupBy(rows, (r) => `${r.cafe}|${r.field}`).values()].map((g) => ({ cafe: g[0].cafe, question: g[0].field, oui: g.find((r) => r.answer === 'yes')?.n ?? 0, non: g.find((r) => r.answer === 'no')?.n ?? 0 }));
}

export async function showContribution(db: Db, id: string) {
  const c = await find(db, id), p = payloadOf(c);
  const [now, cafe, author, near] = await Promise.all([
    readProbe(db, p, c.cafeId),
    c.cafeId ? db.select({ slug: cafes.slug, name: cafes.name, address: cafes.address, status: cafes.status }).from(cafes).where(eq(cafes.id, c.cafeId)).get() : null,
    c.userId ? contributionMetrics(db, c.userId) : null,
    p.kind === 'new_place' ? similarCafes(db, 'fr', p) : [],
  ]);
  const same = c.cafeId || c.kind === 'new_place' ? (await db.select().from(contributions).where(and(ne(contributions.id, c.id), inArray(contributions.status, [...OPEN_STATUS]), eq(contributions.kind, c.kind)))) : [];
  return {
    id: c.id, statut: c.status, type: c.kind, recu: c.createdAt.toISOString(), cafe, revendique: c.cafeId ? await isClaimed(db, c.cafeId) : false,
    propose: proposed(p), mot: p.text ?? null, aLEnvoi: readable(p, c.before), maintenant: readable(p, now), aChange: isOpen(c.status) && c.before !== now,
    photo: c.photoKey, semblables: same.filter((o) => relation(c, o) === 'same').map((o) => o.id), contradictoires: same.filter((o) => relation(c, o) === 'conflict').map((o) => ({ id: o.id, propose: proposed(payloadOf(o)) })),
    ressemblants: near, membre: { id: c.userId, validees: author?.accepted ?? 0 }, decision: c.decidedAt ? { le: c.decidedAt.toISOString(), par: c.decidedBy, source: c.source, motPourLeMembre: c.memberReason } : null,
  };
}

// ── Décisions ────────────────────────────────────────────────────────────────

/** Ce qu'une fermeture laisse en suspens : des nombres, jamais un membre. */
const openVouchers = async (db: Db, cafeId: string) => ({
  offres: await db.$count(offers, and(eq(offers.cafeId, cafeId), eq(offers.status, 'active'))),
  bons: (await db.select({ n: count() }).from(redemptions).innerJoin(offers, eq(offers.id, redemptions.offerId)).where(and(eq(offers.cafeId, cafeId), isNull(redemptions.usedAt))).get())!.n,
});
/** Ligne de journal qui sert de verrou : si `ok` est faux au moment d'écrire, `action` vaut NULL, la colonne le refuse et toute la transaction s'annule. */
const lock = (db: Db, actor: string, ok: SQL, action: string, id: string, payload: unknown, now: Date, before: unknown = null, undoes: string | null = null) => db.insert(auditLog).select(sql`SELECT ${crypto.randomUUID()}, ${actor}, CASE WHEN ${ok} THEN ${action} END, 'contribution', ${id}, ${JSON.stringify(payload)}, ${+now}, NULL, ${actor === OPS_ACTOR ? 'mac' : 'gestion'}, ${before ? JSON.stringify(before) : null}, NULL, ${undoes}`);
/** Une date particulière porte la note du gérant et l'identifiant de son auteur : cet état reste dans la proposition, pas dans l'historique. */
const logged = (p: Payload, state: string | null) => (p.kind === 'exception' ? null : state);
/** Ce que l'historique garde d'une proposition : jamais le mot libre du membre ni le nom de son crédit. Ils restent dans la proposition, qui part avec son compte. */
const impersonal = ({ text: _, credit: __, ...p }: Record<string, unknown>) => p;
/** Gardé avec une validation pour l'annuler exactement : l'origine de la position, et les sources déjà là. */
interface Restore { coordsSource: string | null; sources: { field: string; sourceUrl: string; sourceType: string; verifiedAt: number }[] }
const statusIs = (id: string, list: readonly string[]) => sql`(SELECT status FROM contributions WHERE id = ${id}) IN (${sql.join(list.map((s) => sql`${s}`), sql`, `)})`;

async function commit(db: Db, writes: Write[]) {
  try { await db.batch(writes as [Write, ...Write[]]); } catch (e) {
    const text = `${e instanceof Error ? `${e.message} ${(e.cause as Error | undefined)?.message ?? ''}` : e}`;
    if (/NOT NULL constraint failed: audit_log\.action/.test(text)) throw new OpsError('La fiche ou la proposition a changé pendant la décision. Rien n’a été écrit : relance « show ».', 'La fiche ou la proposition a changé pendant la décision. Rien n’a été écrit : relis, puis décide.');
    throw e;
  }
}

export interface AcceptOptions {
  /** Valeur corrigée (JSON, même forme que `payload`) : c'est elle qui est publiée. */
  value?: string;
  /** La même chose depuis l'espace de gestion : les champs du formulaire d'un membre. */
  form?: FormData;
  /** Ce qui a permis de vérifier : une adresse web, ou quelques mots. Obligatoire. */
  source?: string;
  /** Nouveau café : la fiche déjà publiée. */
  cafe?: string;
  lat?: string; lon?: string;
  /** Fiche tenue par son gérant : il est prévenu, ou d'accord. */
  managerOk?: boolean;
  /** Mot montré au membre. */
  reason?: string;
}

/** Contrôle une valeur corrigée comme un envoi : elle repasse par le formulaire. */
function corrected(c: Contribution, value: string): Payload {
  let v: Record<string, any>;
  try { v = JSON.parse(value); } catch { throw new OpsError('--valeur : JSON illisible'); }
  const f = new FormData();
  const put = (k: string, x: unknown) => { if (x !== null && x !== undefined) f.append(k, String(x)); };
  const merged = { ...c.payload, ...v } as Record<string, any>;
  if (c.kind === 'hours') for (const [d, slots] of Object.entries((v.days ?? merged.days) as Record<string, { opens: string; closes: string }[] | null>)) {
    put('jour', d); put(`j${d}`, slots ? (slots.length ? 'open' : 'closed') : 'unknown');
    if (slots && slots.length > 1) put(`j${d}-deux`, 'oui');
    if (slots && slots.length > 2) throw new OpsError('Deux créneaux par jour au plus.');
    slots?.forEach((s, i) => { put(`j${d}-o${i + 1}`, s.opens); put(`j${d}-c${i + 1}`, s.closes); });
  }
  put('date', merged.date); put('etat', c.kind === 'exception' ? (merged.closed ? 'closed' : 'open') : merged.state);
  if (!merged.closed) { put('ex-o1', merged.opens); put('ex-c1', merged.closes); }
  put('du', merged.from); put('au', merged.to); put('adresse', merged.address); put('cp', merged.postalCode); put('demenage', merged.moved ? 'oui' : 'non');
  put('attribut', merged.attribute); put('valeur', merged.value); put('texte', merged.text ?? 'corrigé par la rédaction');
  put('nom', merged.name); put('ville', merged.city); put('lien', merged.link); put('credit', merged.credit);
  if (c.kind === 'photo' && merged.use !== c.payload.use) throw new OpsError('L’usage d’une photo ne se change pas : le membre n’a pas donné ces accords.');
  return readCorrection(c, f);
}

function readCorrection(c: Contribution, f: FormData): Payload {
  // Le membre a donné son accord pour cet usage de sa photo, pas pour un autre : il ne se corrige pas.
  if (c.kind === 'photo') for (const [k, v] of [['usage', String(c.payload.use)], ['droits', 'oui'], ['publication', 'oui'], ['personnes', 'oui']]) f.set(k, v);
  if (!f.get('texte')) f.set('texte', 'corrigé par la rédaction');
  // Une date passée depuis l'envoi reste corrigeable.
  const today = todayInBrussels(), from = c.kind === 'exception' && String(c.payload.date) < today ? String(c.payload.date) : today;
  try { const { text: _, ...p } = readPayload(c.kind, f, from); return p as Payload; } catch (e) { throw new OpsError(`--valeur refusée (${(e as Error).message})`, 'La correction est incomplète : vérifie les champs.'); }
}

/** Plan d'acceptation : ce qui changera, sans rien écrire. `apply` l'exécute. */
export async function acceptContribution(db: Db, bucket: R2Bucket, id: string, o: AcceptOptions, apply: boolean, now = new Date(), actor = OPS_ACTOR) {
  const c = await find(db, id);
  mustBeOpen(c);
  const asked = payloadOf(c), p = o.form ? readCorrection(c, o.form) : o.value ? corrected(c, o.value) : asked;
  const source = o.source?.trim();
  if (!source) throw new OpsError('--source est requis : une adresse web, ou comment tu as vérifié.', 'Dis comment tu as vérifié : une adresse web, ou quelques mots.');
  if (c.kind !== 'new_place' && !c.cafeId) throw new OpsError('Le café n’existe plus dans la base.');
  const cafe = c.kind === 'new_place' ? await resolveCafe(db, o.cafe ?? (() => { throw new OpsError('--cafe est requis : publie d’abord la fiche, puis donne son slug.', 'Nouveau café : la fiche se crée d’abord. Demande à Claude de l’ajouter au guide.'); })()) : await resolveCafe(db, c.cafeId!);
  if (c.kind === 'new_place' && cafe.status !== 'published') throw new OpsError(`« ${cafe.name} » n’est pas encore publié (${cafe.status}).`);
  if (c.kind === 'new_place') {
    const taken = await db.select({ id: contributions.id }).from(contributions).where(and(eq(contributions.kind, 'new_place'), eq(contributions.cafeId, cafe.id), eq(contributions.status, 'accepted'))).get();
    if (taken) throw new OpsError(`Ce café est déjà attribué à la proposition ${taken.id} : utilise « duplicate ».`);
  }
  const alerts: string[] = [];
  const held = await isClaimed(db, cafe.id), claimed = held && c.kind !== 'new_place' && c.kind !== 'photo';
  if (claimed && !o.managerOk) throw new OpsError(`« ${cafe.name} » est tenu par son gérant : vois avec lui, puis relance avec --gerant-prevenu.`, `« ${cafe.name} » est tenu par son gérant : vois avec lui, puis coche la case.`);

  // La correction peut viser d'autres jours que la demande : la comparaison porte alors sur ce que l'on publie.
  const current = await readProbe(db, p, cafe.id);
  if (await readProbe(db, asked, c.cafeId) !== c.before) throw new OpsError('La fiche a changé depuis l’envoi. Lance « review » pour repartir de la valeur actuelle, puis décide.', 'La fiche a changé depuis l’envoi. Repars de la valeur actuelle, puis décide.');

  const writes: Write[] = [];
  const url = webSource(source);
  const sourced = (field: string) => db.insert(fieldSources).values({ cafeId: cafe.id, field, sourceUrl: url, sourceType: 'vérifié par la rédaction', verifiedAt: now })
    .onConflictDoUpdate({ target: [fieldSources.cafeId, fieldSources.field, fieldSources.sourceUrl], set: { verifiedAt: now, sourceType: 'vérifié par la rédaction' } });
  let photo: { key: string; body: ArrayBuffer; id: string } | null = null, back: string | null = null;
  const restore: Restore = { coordsSource: cafe.coordsSource, sources: p.kind === 'attribute' ? (await db.select().from(fieldSources).where(and(eq(fieldSources.cafeId, cafe.id), eq(fieldSources.field, ATTRIBUTES[p.attribute].value), eq(fieldSources.sourceUrl, url)))).map(({ cafeId: _, ...x }) => ({ ...x, verifiedAt: +x.verifiedAt })) : [] };

  switch (p.kind) {
    case 'hours': {
      const known = Object.entries(p.days).filter((e): e is [string, { opens: string; closes: string }[]] => e[1] !== null);
      if (known.length !== Object.keys(p.days).length) throw new OpsError('Un jour est signalé faux sans la bonne valeur : donne-la avec --valeur.', 'Un jour est signalé faux sans la bonne valeur : corrige-le.');
      const others = await db.select({ d: openingHours.weekday }).from(openingHours).where(eq(openingHours.cafeId, cafe.id));
      // Sans aucun horaire, la fiche n'affiche rien ; avec un seul jour, elle dirait « Fermé » les six autres.
      if (!others.length && known.length < 7) throw new OpsError('La fiche n’a aucun horaire : complète les sept jours avec --valeur, sinon les autres s’afficheraient « Fermé ».', 'La fiche n’a aucun horaire : complète les sept jours, sinon les autres s’afficheraient « Fermé ».');
      for (const [d, slots] of known) {
        writes.push(db.delete(openingHours).where(and(eq(openingHours.cafeId, cafe.id), eq(openingHours.weekday, +d))));
        for (const s of slots) writes.push(db.insert(openingHours).values({ cafeId: cafe.id, weekday: +d, ...s, source: url, verifiedAt: now }));
      }
      break;
    }
    case 'exception':
      if (await db.select({ id: openingExceptions.id }).from(openingExceptions).where(and(eq(openingExceptions.cafeId, cafe.id), eq(openingExceptions.date, p.date), isNotNull(openingExceptions.note))).get()) alerts.push('Le gérant a laissé une note sur cette date : elle disparaît de la fiche.');
      writes.push(db.delete(openingExceptions).where(and(eq(openingExceptions.cafeId, cafe.id), eq(openingExceptions.date, p.date))),
        db.insert(openingExceptions).values({ id: c.id, cafeId: cafe.id, date: p.date, closed: p.closed, opens: p.opens, closes: p.closes, note: null, source: url, createdBy: actor, status: 'approved' }));
      break;
    case 'closure': {
      const status = ({ temporary: 'temp_closed', permanent: 'closed', reopened: 'published' } as const)[p.state];
      if (p.from && p.from > now.toISOString().slice(0, 10)) throw new OpsError(`La fermeture commence le ${p.from} : accepte-la ce jour-là.`);
      if (cafe.status === status) throw new OpsError(`La fiche est déjà « ${status} » : utilise « duplicate » ou « refuse ».`, 'La fiche porte déjà ce statut : refuse, ou regroupe avec la proposition gardée.');
      writes.push(...statusWrites(db, cafe, status, now).writes as unknown as Write[]);
      if (p.state === 'permanent') alerts.push('Fermeture définitive : il faut une preuve officielle ou deux sources. Les bons et les visites ne bougent pas.');
      if (status !== 'published') { const n = await openVouchers(db, cafe.id); if (n.offres || n.bons) alerts.push(`Offres en cours : ${n.offres}. Bons encore à utiliser : ${n.bons}. Vois avec le café.`); }
      if (p.state === 'temporary') alerts.push(p.to ? `À rouvrir après le ${p.to} : « list » te le rappellera.` : 'Sans date de fin : pense à la réouverture (set-status).');
      break;
    }
    case 'address': {
      const at = o.lat && o.lon ? { lat: Number(o.lat), lon: Number(o.lon) } : null;
      if (at && !(Math.abs(at.lat) <= 90 && Math.abs(at.lon) <= 180)) throw new OpsError('--lat et --lon : coordonnées invalides');
      if (p.moved && !at) throw new OpsError('Déménagement : donne la nouvelle position avec --lat et --lon (les tampons se confirment sur place).', 'Déménagement : il faut la nouvelle position sur la carte. Demande à Claude de replacer la fiche.');
      if (p.moved) alerts.push('Déménagement : vérifie que c’est bien le même café. Si c’est une autre adresse du même nom, crée une fiche.');
      else if (!at) alerts.push('Position inchangée sur la carte. Ajoute --lat et --lon si le point était faux lui aussi.');
      writes.push(db.update(cafes).set({ address: p.address, postalCode: p.postalCode ?? cafe.postalCode, ...(at ? { ...at, coordsSource: url } : {}), updatedAt: now }).where(eq(cafes.id, cafe.id)));
      break;
    }
    case 'attribute': {
      if (p.value === 'unknown') throw new OpsError('Le membre ne sait pas : vérifie, puis donne la réponse avec --valeur \'{"value":"yes"}\' ou "no".', 'Le membre ne sait pas : vérifie, puis corrige la réponse.');
      if (current !== p.value) writes.push(toggle(db, cafe.id, p.attribute, p.value === 'yes', now));
      writes.push(sourced(ATTRIBUTES[p.attribute].value));
      break;
    }
    case 'photo': {
      if (p.use !== 'gallery') { alerts.push('Justificatif privé : rien ne sera publié. Il compte comme une proposition validée, pas comme une photo publiée.'); break; }
      // Validation annulée puis reprise : la photo déjà publiée revient, à sa place, si son fichier est toujours là.
      const old = c.mediaId ? await db.select().from(cafeMedia).where(eq(cafeMedia.id, c.mediaId)).get() : null;
      if (old?.erased) throw new OpsError('Cette photo a été effacée pour de bon : elle ne peut plus être publiée.');
      if (old?.status === 'removed' && await bucket.head(old.r2Key)) { back = old.id; writes.push(db.update(cafeMedia).set({ status: 'active', author: p.credit!, altFr: `${cafe.name}, photo d’un membre` }).where(eq(cafeMedia.id, old.id))); break; }
      const obj = c.photoKey ? await bucket.get(c.photoKey) : null;
      if (!obj) throw new OpsError('Photo absente du stockage.');
      // Une clé par essai : de deux clics simultanés, le perdant n'efface que son propre fichier.
      photo = { key: `cafes/${cafe.id}/eclaireur-${ulid(+now)}.webp`, body: await obj.arrayBuffer(), id: ulid(+now) };
      const pos = await db.select({ p: max(cafeMedia.position) }).from(cafeMedia).where(eq(cafeMedia.cafeId, cafe.id)).get();
      writes.push(db.insert(cafeMedia).values({ id: photo.id, cafeId: cafe.id, r2Key: photo.key, sourceUrl: 'https://wheres.coffee/', author: p.credit!, platform: 'membre', retrievedAt: now, altFr: `${cafe.name}, photo d’un membre`, position: (pos?.p ?? -1) + 1 }));
      alerts.push('Regarde la photo avant : personne de reconnaissable sans accord. Puis lance media-variants pour ses tailles.');
      break;
    }
    case 'other': alerts.push('Rien n’est écrit sur la fiche : fais la correction à la main d’abord.'); break;
    case 'new_place': break;
  }
  const out = { id: c.id, type: c.kind, cafe: cafe.slug, avant: readable(p, current), apres: proposed(p), source, tenuParSonGerant: held, alertes: alerts, applique: apply };
  if (!apply) return out;

  if (photo) await bucket.put(photo.key, photo.body, { httpMetadata: { contentType: 'image/webp' } });
  const { kind: _, ...payload } = p;
  const q = probe(p, cafe.id);
  const text = asked.text ? { text: asked.text } : {};
  try {
    await commit(db, [
      lock(db, actor, sql`${statusIs(c.id, OPEN_STATUS)} AND ${heldStill(cafe.id, held)}${q ? sql` AND ${q} IS ${current}` : sql``}`, 'contribution.accepted', c.id, { cafeId: cafe.id, from: c.status, before: logged(asked, current), asked: impersonal(c.payload), published: impersonal(payload), source }, now, restore),
      ...writes,
      db.update(contributions).set({ status: 'accepted', cafeId: cafe.id, payload: { ...payload, ...text }, before: current, after: q ? sql`${q}` : null, source, mediaId: photo?.id ?? back, memberReason: o.reason?.trim() || null, decidedBy: actor, decidedAt: now }).where(eq(contributions.id, c.id)),
    ]);
  } catch (e) { if (photo) await bucket.delete(photo.key); throw e; }
  // Après la transaction : rejouable sans risque. Une coupure ici se rattrape avec « reconcile ».
  const stickers = c.userId ? await awardEclaireurs(db, c.userId, BADGE_RULES.version, now) : [];
  return { ...out, nouveauxStickers: stickers };
}

/** Refus ou doublon : la fiche ne bouge pas, rien n'est compté. `reason` est montrée au membre, `note` reste au journal. */
export async function closeContribution(db: Db, id: string, status: 'refused' | 'duplicate', o: { reason?: string; note?: string; of?: string }, apply: boolean, now = new Date(), actor = OPS_ACTOR) {
  const c = await find(db, id);
  mustBeOpen(c);
  if (status === 'refused' && !o.reason?.trim()) throw new OpsError('--raison est requis : le membre la lira.', 'Écris la raison : le membre la lira.');
  let of: string | null = null;
  if (status === 'duplicate') {
    if (!o.of) throw new OpsError('--de est requis : la proposition gardée.');
    const kept = await find(db, o.of);
    if (kept.id === c.id || kept.kind !== c.kind) throw new OpsError('--de doit être une autre proposition du même type.');
    if (kept.status === 'duplicate') throw new OpsError(`${kept.id} est elle-même un doublon de ${kept.duplicateOf}.`);
    of = kept.id;
  }
  const out = { id: c.id, statut: status, montreAuMembre: o.reason?.trim() ?? null, doublonDe: of, applique: apply };
  if (!apply) return out;
  await commit(db, [
    lock(db, actor, statusIs(c.id, OPEN_STATUS), `contribution.${status}`, c.id, { cafeId: c.cafeId, from: c.status, note: o.note?.trim() || null, of }, now),
    db.update(contributions).set({ status, memberReason: o.reason?.trim() || null, duplicateOf: of, decidedBy: actor, decidedAt: now }).where(eq(contributions.id, c.id)),
  ]);
  return out;
}

/** « À vérifier » : le membre le voit, et la proposition repart de la valeur actuelle de la fiche. */
export async function reviewContribution(db: Db, id: string, apply: boolean, now = new Date(), actor = OPS_ACTOR) {
  const c = await find(db, id), p = payloadOf(c);
  mustBeOpen(c);
  const current = await readProbe(db, p, c.cafeId);
  const out = { id: c.id, statut: 'review', aLEnvoi: readable(p, c.before), maintenant: readable(p, current), propose: proposed(p), applique: apply };
  if (apply) await commit(db, [
    lock(db, actor, statusIs(c.id, OPEN_STATUS), 'contribution.review', c.id, { from: c.status, before: logged(p, c.before), now: logged(p, current) }, now),
    db.update(contributions).set({ status: 'review', before: current }).where(eq(contributions.id, c.id)),
  ]);
  return out;
}

export const REOPENABLE: readonly ContributionStatus[] = ['refused', 'duplicate', 'cancelled'];
/** Reprend un refus, un doublon ou une annulation posés par erreur : la proposition revient dans la file, face à la valeur actuelle de la fiche. */
export async function reopenContribution(db: Db, id: string, now = new Date(), actor = OPS_ACTOR) {
  const c = await find(db, id), p = payloadOf(c);
  if (!REOPENABLE.includes(c.status)) throw new OpsError(`Seul un refus ou un doublon se reprend, ou une annulation (${c.status}).`);
  await commit(db, [
    lock(db, actor, statusIs(c.id, [c.status]), 'contribution.reopened', c.id, { from: c.status, reason: c.memberReason, of: c.duplicateOf }, now),
    db.update(contributions).set({ status: 'review', before: await readProbe(db, p, c.cafeId), memberReason: null, duplicateOf: null, decidedBy: null, decidedAt: null }).where(eq(contributions.id, c.id)),
  ]);
}

/** Annule une acceptation : la fiche reprend sa valeur d'avant, sauf si quelqu'un l'a changée depuis. Les stickers acquis restent ; ceux qui ne tiennent plus sont signalés. */
export async function undoContribution(db: Db, bucket: R2Bucket, id: string, o: { reason?: string; managerOk?: boolean }, apply: boolean, now = new Date(), actor = OPS_ACTOR) {
  const c = await find(db, id), p = payloadOf(c);
  if (c.status !== 'accepted') throw new OpsError(`Seule une proposition validée s’annule (${c.status}).`);
  const current = await readProbe(db, p, c.cafeId);
  if (c.after !== null && current !== c.after) throw new OpsError(`La fiche a changé depuis (maintenant : ${readable(p, current)}). Annuler écraserait ce changement : corrige-la à la main.`);
  const writes: Write[] = [], cafeId = c.cafeId!, alerts: string[] = [];
  // Absent d'une validation d'avant le 25/12/2026 : l'annulation se fait alors sans ces deux détails.
  const said = await db.select({ id: auditLog.id, before: auditLog.before }).from(auditLog).where(and(eq(auditLog.entity, 'contribution'), eq(auditLog.entityId, c.id), eq(auditLog.action, 'contribution.accepted'))).orderBy(desc(auditLog.createdAt)).limit(1).get(), kept = said?.before as Restore | null | undefined;
  // Une validation plus récente sur la même donnée la confirme : annuler celle-ci la déferait aussi.
  const newer = and(eq(contributions.cafeId, cafeId), eq(contributions.kind, c.kind), eq(contributions.status, 'accepted'), ne(contributions.id, c.id), gte(contributions.decidedAt, c.decidedAt!)), others = await db.select().from(contributions).where(newer);
  const same = others.find((o) => relation(c, o));
  if (same) throw new OpsError(`Une proposition validée plus tard porte sur la même donnée (${same.id}). Annule d’abord celle-là, ou corrige la fiche.`, 'Une proposition validée plus tard porte sur la même donnée. Annule d’abord celle-là.');
  const columns = p.kind === 'closure' ? ['status'] : p.kind === 'address' ? ['address', 'postal_code', 'lat', 'lon'] : p.kind === 'attribute' ? [ATTRIBUTES[p.attribute].column] : [];
  if (columns.length && await changedSince(db, 'cafe', cafeId, c.decidedAt!, [...columns.map((x) => cell('cafes', { id: cafeId }, x)), ...(p.kind === 'attribute' ? [cell('field_sources', { cafe_id: cafeId, field: ATTRIBUTES[p.attribute].value, source_url: webSource(c.source ?? '') }, '*')] : [])])) throw new OpsError('Une opération plus récente a touché la même donnée. Corrige la fiche plutôt que d’annuler.');
  if (c.before !== null && c.after !== null && c.before !== c.after) switch (p.kind) {
    case 'hours':
      writes.push(db.delete(openingHours).where(and(eq(openingHours.cafeId, cafeId), inArray(openingHours.weekday, Object.keys(p.days).map(Number)))));
      for (const [weekday, opens, closes, source, at] of JSON.parse(c.before) as [number, string, string, string, number][]) writes.push(db.insert(openingHours).values({ cafeId, weekday, opens, closes, source, verifiedAt: new Date(at) }));
      break;
    case 'exception':
      writes.push(db.delete(openingExceptions).where(and(eq(openingExceptions.cafeId, cafeId), eq(openingExceptions.date, p.date))));
      for (const [eid, closed, opens, closes, note, source, createdBy, status] of JSON.parse(c.before) as [string, number, string, string, string, string, string, 'approved'][]) writes.push(db.insert(openingExceptions).values({ id: eid, cafeId, date: p.date, closed: !!closed, opens, closes, note, source, createdBy, status }));
      break;
    case 'closure': writes.push(...statusWrites(db, await resolveCafe(db, cafeId), c.before as 'published', now).writes as unknown as Write[]); break;
    case 'address': { const [address, postalCode, lat, lon] = JSON.parse(c.before) as [string, string | null, number, number]; writes.push(db.update(cafes).set({ address, postalCode, lat, lon, ...(kept ? { coordsSource: kept.coordsSource } : {}), updatedAt: now }).where(eq(cafes.id, cafeId))); break; }
    case 'attribute': writes.push(toggle(db, cafeId, p.attribute, c.before === 'yes', now)); break;
  }
  if (p.kind === 'attribute') {
    // Seule la source ajoutée par cette validation part ; une source plus ancienne à la même adresse reprend sa date.
    const url = URL.canParse(c.source ?? '') && c.source!.startsWith('http') ? c.source! : METHOD_URL;
    writes.push(db.delete(fieldSources).where(and(eq(fieldSources.cafeId, cafeId), eq(fieldSources.field, ATTRIBUTES[p.attribute].value), eq(fieldSources.sourceUrl, url), eq(fieldSources.sourceType, 'vérifié par la rédaction'), eq(fieldSources.verifiedAt, c.decidedAt!))));
    for (const x of kept?.sources ?? []) writes.push(db.insert(fieldSources).values({ ...x, cafeId, verifiedAt: new Date(x.verifiedAt) }).onConflictDoNothing());
  }
  if (p.kind === 'new_place') alerts.push('La fiche du café reste publiée : change son statut avec set-status si elle doit partir.');
  if (p.kind === 'other') alerts.push('Rien n’avait été écrit par cette commande : défais la correction à la main.');
  if (c.mediaId) { alerts.push('La photo quitte la fiche. Elle peut revenir pendant 90 jours : reprends la proposition, puis valide-la.'); writes.push(db.update(cafeMedia).set({ status: 'removed' }).where(eq(cafeMedia.id, c.mediaId))); }
  // Même règle qu'à la validation : la fiche a pu être reprise par un gérant entre les deux.
  const held = await isClaimed(db, cafeId);
  if (held && writes.length && p.kind !== 'photo' && !o.managerOk) throw new OpsError('La fiche est tenue par son gérant : vois avec lui, puis relance avec --gerant-prevenu.', 'La fiche est tenue par son gérant : vois avec lui, puis coche la case.');
  const out = { id: c.id, avant: readable(p, current), apres: readable(p, c.before), tenuParSonGerant: held, alertes: alerts, applique: apply };
  if (!apply) return out;
  const q = probe(p, cafeId);
  await commit(db, [
    lock(db, actor, sql`${statusIs(c.id, ['accepted'])} AND ${heldStill(cafeId, held)} AND (SELECT count(*) FROM contributions WHERE ${newer}) = ${others.length}${q ? sql` AND ${q} IS ${c.after}` : sql``}`, 'contribution.cancelled', c.id, { cafeId, before: logged(p, c.after), after: logged(p, c.before), reason: o.reason?.trim() || null }, now, null, said?.id ?? null),
    ...writes,
    db.update(contributions).set({ status: 'cancelled', memberReason: o.reason?.trim() || null, decidedBy: actor, decidedAt: now }).where(eq(contributions.id, c.id)),
  ]);
  return { ...out, stickersARevoir: c.userId ? await unearned(db, c.userId) : [] };
}

/** Stickers détenus au-dessus du compte actuel : à regarder, jamais retirés d'office. */
async function unearned(db: Db, userId: string) {
  const m = await contributionMetrics(db, userId);
  const held = await db.all<{ badge_id: string }>(sql`SELECT badge_id FROM user_badges WHERE user_id = ${userId}`);
  return held.map((h) => h.badge_id).filter((id) => { const r = ECLAIREUR_STICKERS[id as keyof typeof ECLAIREUR_STICKERS]; return r && m[r[0]] < r[1]; });
}

/** Rejoue l'attribution des stickers pour tous les contributeurs (après une coupure). Sans `apply`, compte seulement. */
export async function reconcileStickers(db: Db, apply: boolean) {
  const users = await db.selectDistinct({ id: contributions.userId }).from(contributions).where(eq(contributions.status, 'accepted'));
  const out: { membre: string; ajoutes?: string[]; aRevoir: string[] }[] = [];
  for (const { id } of users) if (id) {
    const ajoutes = apply ? await awardEclaireurs(db, id, BADGE_RULES.version) : undefined;
    const aRevoir = await unearned(db, id);
    if (ajoutes?.length || aRevoir.length) out.push({ membre: id, ajoutes, aRevoir });
  }
  return { membres: users.length, ecarts: out, applique: apply };
}

// ── Espace de gestion ────────────────────────────────────────────────────────

export const pendingContributions = (db: Db) => db.$count(contributions, inArray(contributions.status, [...OPEN_STATUS]));

/** Avant et après, ligne par ligne : un jour par ligne pour des horaires. */
export function compare(p: Payload & { text?: string }, before: string | null): { label: string | null; before: string; after: string }[] {
  if (p.kind !== 'hours') return [{ label: null, before: readable(p, before), after: proposed(p) }];
  return Object.entries(p.days).map(([d, slots]) => {
    const one: Payload = { kind: 'hours', days: { [d]: slots } }, bare = (s: string) => s.slice(s.indexOf(' : ') + 3);
    return { label: DAYS[+d], before: before === null ? readable(p, before) : bare(readable(one, before)), after: bare(proposed(one)) };
  });
}

/** Tout ce que l'écran d'une proposition montre. Rien sur le membre, sauf combien de ses propositions ont été validées. */
export async function contributionScreen(db: Db, bucket: R2Bucket, id: string) {
  const c = await find(db, id), p = payloadOf(c), open = isOpen(c.status);
  const [now, cafe, author, twins, history, near] = await Promise.all([
    open ? readProbe(db, p, c.cafeId) : c.before,
    c.cafeId ? db.select({ cafe: cafes, city: cities.nameFr, path: sql<string>`${countries.slug} || '/' || ${cities.slug} || '/' || ${cafes.slug} || '/'` }).from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).innerJoin(countries, eq(countries.id, cities.countryId)).where(eq(cafes.id, c.cafeId)).get() : undefined,
    c.userId ? contributionMetrics(db, c.userId) : null,
    db.select().from(contributions).where(and(ne(contributions.id, c.id), inArray(contributions.status, [...OPEN_STATUS, 'accepted']), eq(contributions.kind, c.kind), c.cafeId ? eq(contributions.cafeId, c.cafeId) : sql`${contributions.cafeId} IS NULL`)).orderBy(desc(contributions.createdAt)).limit(30),
    decisions(db, { id: c.id }),
    p.kind === 'new_place' ? similarCafes(db, 'fr', p) : [],
  ]);
  const claimed = c.cafeId ? await isClaimed(db, c.cafeId) : false;
  // Le plan de la validation, sans rien écrire : ce qui l'empêche, s'il y a quelque chose.
  const blocked = open ? await acceptContribution(db, bucket, id, { source: '-', managerOk: true }, false).then(() => null, (e) => { if (e instanceof OpsError) return e.web; throw e; }) : null;
  return {
    c, p, open, claimed, cafe, near, blocked, history, stale: open && c.before !== now, rows: compare(p, now), accepted: author?.accepted ?? 0,
    // Le même café et le même type suffisent pour regrouper : `same` dit seulement si le contenu est identique.
    twins: twins.filter((o) => c.cafeId || relation(c, o) === 'same').map((o) => ({ id: o.id, open: isOpen(o.status), photo: !!o.photoKey, at: o.createdAt, text: payloadOf(o).text ?? null, says: proposed(payloadOf(o)), same: relation(c, o) === 'same' })),
  };
}

/** Règle d'un coup des signalements du même café et du même type : doublons de la proposition validée, ou refusés avec elle. Rend ceux qui n'ont pas suivi. */
export async function closeTwins(db: Db, id: string, ids: string[], status: 'refused' | 'duplicate', reason: string | undefined, actor: string): Promise<number> {
  if (!ids.length) return 0;
  const c = await find(db, id);
  const rows = await db.select().from(contributions).where(and(inArray(contributions.id, ids.slice(0, 30)), ne(contributions.id, id), eq(contributions.kind, c.kind), inArray(contributions.status, [...OPEN_STATUS])));
  // Un nouveau café validé porte sa fiche, son jumeau pas encore : le contenu tranche.
  const mine = rows.filter((o) => (o.cafeId ? o.cafeId === c.cafeId : relation({ ...c, cafeId: null }, o) === 'same'));
  let done = 0;
  for (const o of mine) try { await closeContribution(db, o.id, status, { reason, of: id }, true, new Date(), actor); done += 1; } catch (e) { if (!(e instanceof OpsError)) throw e; }
  return ids.length - done;
}

/** Villes et cafés qui ont au moins une proposition : les choix des filtres. */
export const contributionPlaces = (db: Db) => db.selectDistinct({ slug: cafes.slug, name: cafes.name, city: cities.nameFr }).from(contributions).innerJoin(cafes, eq(cafes.id, contributions.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId)).orderBy(cafes.name);

/** La plus ancienne encore ouverte, pour enchaîner. */
export const nextContribution = (db: Db) => db.select({ id: contributions.id }).from(contributions).where(inArray(contributions.status, [...OPEN_STATUS])).orderBy(asc(contributions.createdAt)).limit(1).get();

/** Décisions, la plus récente d'abord ; `before` : la suite de la page précédente. */
export function decisions(db: Db, f: { id?: string; before?: Date; limit?: number } = {}) {
  return db.select({ at: auditLog.createdAt, action: auditLog.action, actor: auditLog.actorId, id: contributions.id, kind: contributions.kind, payload: contributions.payload, cafe: cafes.name })
    .from(auditLog).innerJoin(contributions, eq(contributions.id, auditLog.entityId)).leftJoin(cafes, eq(cafes.id, contributions.cafeId))
    .where(and(eq(auditLog.entity, 'contribution'), f.id ? eq(auditLog.entityId, f.id) : undefined, f.before ? lt(auditLog.createdAt, f.before) : undefined))
    .orderBy(desc(auditLog.createdAt)).limit(f.limit ?? 50);
}
