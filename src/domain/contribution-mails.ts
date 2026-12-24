// E-mails à la rédaction pour les Éclaireurs : une fermeture signalée part tout de suite, le reste dans un récapitulatif du matin.
// Jamais dans un e-mail : la photo privée, le mot libre du membre, son pseudo ou son adresse.
import { and, asc, desc, eq, inArray, lte } from 'drizzle-orm';
import type { Db } from '../db/client';
import { auditLog, cafes, cities, contributions } from '../db/schema';
import { type Mail, sendMail } from '../lib/email';
import { CONTRIBUTIONS_PATH } from '../lib/gestion';
import { opsMail } from './claims';
import { OPEN_STATUS, payloadOf } from './contributions';

const HOUR = 3_600_000;
export const REMIND_AFTER_MS = 72 * HOUR;
const LINES = 50;
const HOW = 'Pour décider : le lien ouvre la proposition, une fois connecté.';
const link = (id: string) => `https://wheres.coffee${CONTRIBUTIONS_PATH}${id}/`;
const LABEL = { hours: 'Horaires', exception: 'Date particulière', closure: 'Fermeture', address: 'Adresse', attribute: 'Équipement ou spécialité', photo: 'Photo', other: 'Autre précision', new_place: 'Nouveau café' } as const;

const rows = (db: Db) => db.select({ c: contributions, cafe: cafes.name, address: cafes.address, city: cities.nameFr }).from(contributions)
  .leftJoin(cafes, eq(cafes.id, contributions.cafeId)).leftJoin(cities, eq(cities.id, cafes.cityId));
type Row = Awaited<ReturnType<typeof rows>>[number];

function subjectOf({ c, cafe, address, city }: Row): string {
  const p = payloadOf(c);
  const where = p.kind === 'new_place' ? `${p.name}, ${p.city}` : cafe ? `${cafe}, ${address}, ${city}` : 'café retiré du guide';
  const what = p.kind !== 'closure' ? LABEL[p.kind] : p.state === 'permanent' ? 'Fermeture définitive' : p.state === 'reopened' ? 'Réouverture' : 'Fermeture temporaire';
  return `${what} : ${where}`.replace(/\s+/g, ' ');
}

/** Alerte immédiate. Un e-mail qui ne part pas ne fait pas échouer l'envoi du membre : le récapitulatif reprend la proposition. */
export async function alertClosure(db: Db, id: string, send: (m: Mail) => Promise<void> = sendMail): Promise<void> {
  try {
    const row = await rows(db).where(eq(contributions.id, id)).get();
    if (!row) return;
    const p = payloadOf(row.c);
    if (p.kind !== 'closure' || p.state === 'reopened') return;
    const dates = [p.from && `Depuis le : ${p.from}`, p.to && `Jusqu'au : ${p.to}`].filter((l) => typeof l === 'string');
    await send(opsMail(`Fermeture signalée : ${row.cafe}`, [subjectOf(row), ...dates, `Photo jointe à la proposition : ${row.c.photoKey ? 'oui, privée' : 'non'}`, link(id), '', 'La fiche n’a pas changé.'], HOW));
  } catch (e) {
    console.error(JSON.stringify({ message: 'éclaireurs: alerte non envoyée', id, error: String(e) }));
  }
}

/**
 * Récapitulatif du matin : part si une proposition est arrivée, ou vient de passer 72 h, depuis le dernier envoi. Rien sinon.
 * Le journal garde l'heure du dernier envoi : un matin raté se rattrape le lendemain, un double passage n'envoie rien deux fois.
 */
export async function sendContributionDigest(db: Db, now = new Date(), send: (m: Mail) => Promise<void> = sendMail): Promise<boolean> {
  const last = await db.select({ at: auditLog.createdAt }).from(auditLog).where(eq(auditLog.entity, 'contribution_digest')).orderBy(desc(auditLog.createdAt)).get();
  const since = +(last?.at ?? 0);
  const open = await rows(db).where(and(inArray(contributions.status, [...OPEN_STATUS]), lte(contributions.createdAt, now))).orderBy(asc(contributions.createdAt));
  const fresh = open.filter(({ c }) => +c.createdAt > since);
  const late = open.filter(({ c }) => +now - +c.createdAt >= REMIND_AFTER_MS);
  if (!fresh.length && !late.some(({ c }) => +c.createdAt > since - REMIND_AFTER_MS)) return false;

  const line = (r: Row) => `- ${subjectOf(r)} (${age(+now - +r.c.createdAt)}${r.c.photoKey ? ', photo privée' : ''})\n  ${link(r.c.id)}`;
  const recent = open.filter((r) => !late.includes(r));
  const block = (title: string, list: Row[]) => (list.length ? ['', `${title} (${list.length})`, ...list.slice(0, LINES).map(line), ...(list.length > LINES ? [`… et ${list.length - LINES} de plus`] : [])] : []);
  await send(opsMail(late.length ? `${open.length} en attente, dont ${late.length} depuis plus de 72 h` : `${open.length} en attente`,
    [`Propositions des Éclaireurs en attente : ${open.length}. Nouvelles depuis le dernier e-mail : ${fresh.length}.`, ...block('Sans réponse depuis plus de 72 h', late), ...block('En attente', recent)], HOW));
  await db.insert(auditLog).values({ id: crypto.randomUUID(), actorId: null, action: 'contribution.digest', entity: 'contribution_digest', entityId: null, payload: { open: open.length, fresh: fresh.length, late: late.length }, createdAt: now });
  return true;
}
const age = (ms: number) => (ms < HOUR ? 'moins d’une heure' : ms < 48 * HOUR ? `${Math.floor(ms / HOUR)} h` : `${Math.floor(ms / (24 * HOUR))} jours`);
