// Amis : amitié réciproque sur demande. Deux amis acceptés voient l'un de l'autre les cafés où l'autre a un tampon (visite confirmée),
// la semaine de ses derniers tampons et sa place au classement du mois entre amis ; rien d'autre, et `friends_hide_visits` coupe même ça.
// Aucune réponse ne dit si un pseudo existe, ni si l'on a été refusé ou bloqué : la demande est gardée dans tous les cas et reste « en attente »
// pour son auteur (`declined_at` la cache seulement à son destinataire), jusqu'à ce qu'il l'annule lui-même.
import { and, count, eq, isNotNull, isNull, notInArray, or, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { friendships, user, userBlocks } from '../db/schema';
import { ulid } from '../lib/id';
import { HANDLE, leaderboard, monthStart } from './leaderboard';
import { addDays, todayInBrussels } from './secret-stickers';
import { monday } from './streak';

/** Demandes en attente qu'un membre peut avoir envoyées en même temps. */
export const PENDING_MAX = 20;

/** Dite avant d'envoyer ou d'accepter une demande. */
export const FRIEND_SEES = 'Une fois amis, chacun voit les cafés où l’autre a un tampon, la semaine de ses derniers tampons et sa place au classement du mois entre amis\u00a0: jamais ses visites notées, ses notes, ses photos ni l’heure.';

/** Codes renvoyés à l'écran (?ami=…) : jamais de texte libre ni de pseudo dans l'URL. */
export const FRIEND_ERRORS = {
  pseudo: 'Un pseudo fait 3 à 24 caractères\u00a0: lettres minuscules, chiffres ou tirets.',
  toi: 'C’est ton propre pseudo.',
  'sans-pseudo': 'Choisis d’abord un pseudo dans Paramètres\u00a0: c’est lui que tes amis verront.',
  limite: `Tu as déjà ${PENDING_MAX} demandes en attente. Annule-en une pour en envoyer une autre.`,
  introuvable: 'Cette demande n’existe plus.',
} as const;
export class FriendError extends Error {
  constructor(public code: keyof typeof FRIEND_ERRORS) { super(FRIEND_ERRORS[code]); }
}

const f = friendships;
const between = (a: string, b: string) => or(and(eq(f.fromId, a), eq(f.toId, b)), and(eq(f.fromId, b), eq(f.toId, a)));
const blockedBy = (db: Db, userId: string) => db.select({ id: userBlocks.blockedId }).from(userBlocks).where(eq(userBlocks.blockerId, userId));
/** Identifiants des amis acceptés de `me`. */
const FRIENDS = (me: string) => sql`SELECT CASE WHEN from_id = ${me} THEN to_id ELSE from_id END FROM friendships WHERE accepted_at IS NOT NULL AND (from_id = ${me} OR to_id = ${me})`;
/** `me` cache ses passages : réciproque, il ne voit plus ceux de ses amis non plus. */
const HIDDEN = (me: string) => sql`(SELECT friends_hide_visits FROM "user" WHERE id = ${me})`;
/** Ceux dont `me` voit les tampons : amis acceptés, quand ni eux ni lui ne cachent leurs passages. */
const VISIBLE = (me: string) => sql`SELECT id FROM "user" WHERE friends_hide_visits = 0 AND ${HIDDEN(me)} = 0 AND id IN (${FRIENDS(me)})`;

/**
 * Demande par pseudo exact. Même résultat que le pseudo existe ou non, et que son titulaire ait bloqué le demandeur ou non :
 * une ligne « en attente » que l'autre ne verra simplement jamais. Un membre que le demandeur a bloqué est traité comme un pseudo inconnu.
 * Si l'autre avait déjà demandé, les deux deviennent amis.
 * shortcut: une demande à un pseudo pas encore pris n'est pas livrée quand quelqu'un le prend ensuite (il faut l'annuler et la refaire) ;
 * deux demandes croisées à la même milliseconde peuvent laisser deux lignes. À durcir (index sur la paire) si l'usage grandit.
 */
export async function requestFriend(db: Db, userId: string, raw: string): Promise<{ id: string; friends: boolean }> {
  const handle = raw.trim().replace(/^@/, '').toLowerCase();
  if (!HANDLE.test(handle)) throw new FriendError('pseudo');
  const me = await db.select({ handle: user.handle }).from(user).where(eq(user.id, userId)).get();
  if (!me?.handle) throw new FriendError('sans-pseudo');
  if (me.handle === handle) throw new FriendError('toi');
  const target = await db.select({ id: user.id }).from(user).where(and(eq(user.handle, handle), notInArray(user.id, blockedBy(db, userId)))).get();
  const toId = target?.id ?? null;
  const old = await db.select().from(f).where(or(and(eq(f.fromId, userId), eq(f.toHandle, handle), isNull(f.acceptedAt)), toId ? between(userId, toId) : undefined)).get();
  if (old?.toId === userId && !old.acceptedAt) await db.update(f).set({ acceptedAt: new Date(), declinedAt: null }).where(eq(f.id, old.id));
  if (old) return { id: old.id, friends: !!old.acceptedAt || old.toId === userId };
  const pending = await db.select({ n: count() }).from(f).where(and(eq(f.fromId, userId), isNull(f.acceptedAt))).get();
  if ((pending?.n ?? 0) >= PENDING_MAX) throw new FriendError('limite');
  const id = ulid();
  await db.insert(f).values({ id, fromId: userId, toHandle: handle, toId, createdAt: new Date() });
  return { id, friends: false };
}

/** Accepte une demande reçue (jamais une demande refusée ni celle d'un membre que l'on a bloqué : elles ne sont pas montrées). */
export async function acceptFriend(db: Db, userId: string, id: string): Promise<void> {
  const done = await db.update(f).set({ acceptedAt: new Date() })
    .where(and(eq(f.id, id), eq(f.toId, userId), isNull(f.acceptedAt), isNull(f.declinedAt), notInArray(f.fromId, blockedBy(db, userId)))).returning({ id: f.id });
  if (!done.length) throw new FriendError('introuvable');
}

/**
 * Annule sa demande, refuse celle d'un autre ou retire un ami ; l'autre n'est prévenu de rien. Une demande refusée n'est pas effacée :
 * elle disparaîtrait de la liste de son auteur, qui saurait alors que le pseudo existe et qu'on lui a dit non.
 */
export async function dropFriend(db: Db, userId: string, id: string): Promise<'annulee' | 'refusee' | 'retire'> {
  const refused = await db.update(f).set({ declinedAt: new Date() })
    .where(and(eq(f.id, id), eq(f.toId, userId), isNull(f.acceptedAt), isNull(f.declinedAt))).returning({ id: f.id });
  if (refused.length) return 'refusee';
  const [r] = await db.delete(f).where(and(eq(f.id, id), or(eq(f.fromId, userId), and(eq(f.toId, userId), isNotNull(f.acceptedAt))))).returning();
  if (!r) throw new FriendError('introuvable');
  return r.acceptedAt ? 'retire' : 'annulee';
}

/** Un blocage défait l'amitié et efface les demandes du bloqueur ; celles du membre bloqué restent chez lui, refusées sans qu'il le sache. */
export async function unfriend(db: Db, blocker: string, blocked: string): Promise<void> {
  await db.batch([
    db.update(f).set({ declinedAt: new Date() }).where(and(eq(f.fromId, blocked), eq(f.toId, blocker), isNull(f.acceptedAt), isNull(f.declinedAt))),
    db.delete(f).where(and(between(blocker, blocked), or(isNotNull(f.acceptedAt), eq(f.fromId, blocker)))),
  ]);
}

/** Bloque l'auteur d'une demande reçue : plus aucune demande de sa part n'arrive, et il ne l'apprend pas. */
export async function blockRequester(db: Db, userId: string, id: string): Promise<void> {
  const r = await db.select({ fromId: f.fromId }).from(f).where(and(eq(f.id, id), eq(f.toId, userId), isNull(f.acceptedAt), isNull(f.declinedAt))).get();
  if (!r) throw new FriendError('introuvable');
  await db.insert(userBlocks).values({ blockerId: userId, blockedId: r.fromId, createdAt: new Date() }).onConflictDoNothing();
  await unfriend(db, userId, r.fromId);
}

/** Demandes reçues en attente (signal discret de Moi et du passeport). */
export async function pendingRequests(db: Db, userId: string): Promise<number> {
  const r = await db.select({ n: count() }).from(f).where(and(eq(f.toId, userId), isNull(f.acceptedAt), isNull(f.declinedAt), notInArray(f.fromId, blockedBy(db, userId)))).get();
  return r?.n ?? 0;
}

/** Où en sont deux membres, vu par `userId` (page membre). Être refusé ou bloqué par l'autre ne change rien à ce que l'on voit. */
export async function friendState(db: Db, userId: string, otherId: string) {
  if (userId === otherId) return { kind: 'self' as const };
  if (await db.select({ id: userBlocks.blockedId }).from(userBlocks).where(and(eq(userBlocks.blockerId, userId), eq(userBlocks.blockedId, otherId))).get()) return { kind: 'blocked' as const };
  const r = await db.select().from(f).where(between(userId, otherId)).get();
  if (!r || (r.toId === userId && !r.acceptedAt && r.declinedAt)) return { kind: 'none' as const };
  return { kind: r.acceptedAt ? 'friends' as const : r.fromId === userId ? 'out' as const : 'in' as const, id: r.id };
}

/** La semaine d'un tampon, jamais le jour ni l'heure. */
export function weekLabel(at: number, now = new Date()): string {
  const week = monday(todayInBrussels(new Date(at))), cur = monday(todayInBrussels(now));
  if (week === cur) return 'cette semaine';
  if (week === addDays(cur, -7)) return 'la semaine dernière';
  return `semaine du ${new Date(`${week}T12:00:00Z`).toLocaleDateString('fr-BE', { day: 'numeric', month: 'long', timeZone: 'UTC', ...(week.slice(0, 4) !== cur.slice(0, 4) && { year: 'numeric' }) })}`;
}

/**
 * La page « Mes amis ». incoming : demandes reçues ; outgoing : envoyées, sous le pseudo saisi (rien de plus, que le pseudo existe ou non) ;
 * friends : amis acceptés avec, sauf si l'un des deux cache ses passages (hides), leur nombre de cafés tamponnés et leurs trois derniers tampons (café et semaine).
 * `linked` : profil public, seule condition pour un lien vers /membres/.
 */
export async function listFriends(db: Db, userId: string, now = new Date()) {
  const [rows, stamps] = await Promise.all([
    db.all<{ id: string; mine: number; toHandle: string; accepted: number; uid: string | null; handle: string | null; linked: number; hides: number }>(sql`
      SELECT f.id, f.from_id = ${userId} AS mine, f.to_handle AS toHandle, f.accepted_at IS NOT NULL AS accepted,
        u.id AS uid, u.handle, u.profile_public AS linked, (u.friends_hide_visits OR ${HIDDEN(userId)}) AS hides
      FROM friendships f LEFT JOIN "user" u ON u.id = CASE WHEN f.from_id = ${userId} THEN f.to_id ELSE f.from_id END
      WHERE (f.from_id = ${userId} OR f.to_id = ${userId})
        AND NOT (f.to_id = ${userId} AND f.accepted_at IS NULL AND (f.declined_at IS NOT NULL OR f.from_id IN (SELECT blocked_id FROM user_blocks WHERE blocker_id = ${userId})))
      ORDER BY COALESCE(f.accepted_at, f.created_at) DESC`),
    db.all<{ uid: string; name: string; slug: string; citySlug: string; countrySlug: string; at: number }>(sql`
      SELECT v.user_id AS uid, c.name, c.slug, ci.slug AS citySlug, co.slug AS countrySlug,
        MAX(COALESCE(v.confirmed_at, CAST(strftime('%s', v.visited_on) AS INTEGER) * 1000)) AS at
      FROM visits v JOIN cafes c ON c.id = v.cafe_id JOIN cities ci ON ci.id = c.city_id JOIN countries co ON co.id = ci.country_id
      WHERE v.confirmation = 'confirmed' AND v.user_id IN (${VISIBLE(userId)})
      GROUP BY v.user_id, c.id ORDER BY at DESC`),
  ]);
  const who = (r: (typeof rows)[number]) => ({ id: r.id, handle: r.handle, linked: !!r.linked });
  return {
    incoming: rows.filter((r) => !r.accepted && !r.mine).map(who),
    outgoing: rows.filter((r) => !r.accepted && r.mine).map((r) => ({ id: r.id, handle: r.toHandle })),
    friends: rows.filter((r) => r.accepted).map((r) => {
      const mine = stamps.filter((s) => s.uid === r.uid);
      return { ...who(r), hides: !!r.hides, cafes: mine.length,
        last: mine.slice(0, 3).map((s) => ({ name: s.name, href: `/${s.countrySlug}/${s.citySlug}/${s.slug}/`, week: weekLabel(s.at, now) })) };
    }),
  };
}

/** Classement du mois entre amis : le calcul de « Ce mois-ci », limité au membre et à ses amis qui montrent leurs passages. */
export const friendBoard = (db: Db, userId: string, now = new Date()) =>
  leaderboard(db, { since: monthStart(now), among: sql`SELECT ${userId} UNION ${VISIBLE(userId)}` });

/** Pseudos (triés, sans date) des amis qui ont un tampon dans ce café ; null pour un ami sans pseudo. */
export async function friendsAt(db: Db, userId: string, cafeId: string): Promise<(string | null)[]> {
  const rows = await db.all<{ handle: string | null }>(sql`SELECT u.handle FROM "user" u
    WHERE u.id IN (${VISIBLE(userId)}) AND EXISTS (SELECT 1 FROM visits v WHERE v.user_id = u.id AND v.cafe_id = ${cafeId} AND v.confirmation = 'confirmed')
    ORDER BY u.handle IS NULL, u.handle`);
  return rows.map((r) => r.handle);
}

/** « Léa et 2 amis ont un tampon ici », sans date ; null si aucun ami n'en a. */
export function friendsHereLine(handles: (string | null)[]): string | null {
  const n = handles.length, first = handles[0];
  if (!n) return null;
  if (!first) return n === 1 ? 'Un ami a un tampon ici.' : `${n} amis ont un tampon ici.`;
  return n === 1 ? `${first} a un tampon ici.` : `${first} et ${n - 1} ami${n > 2 ? 's' : ''} ont un tampon ici.`;
}

/**
 * Vrai quand le tampon posé entre `from` et `to` est le premier du membre dans ce café, qu'il a au moins un ami dont il voit
 * les passages, et qu'aucun d'eux n'a de tampon ici.
 */
export async function firstAmongFriends(db: Db, userId: string, cafeId: string, from: Date, to: Date): Promise<boolean> {
  const mine = sql`SELECT COUNT(*) FROM visits WHERE user_id = ${userId} AND cafe_id = ${cafeId} AND confirmation = 'confirmed'`;
  const [r] = await db.all<{ mine: number; fresh: number; friends: number; here: number }>(sql`SELECT (${mine}) AS mine,
    (${mine} AND confirmed_at BETWEEN ${+from} AND ${+to}) AS fresh,
    (SELECT COUNT(*) FROM (${VISIBLE(userId)})) AS friends,
    (SELECT COUNT(*) FROM visits WHERE cafe_id = ${cafeId} AND confirmation = 'confirmed' AND user_id IN (${VISIBLE(userId)})) AS here`);
  return r.mine === 1 && r.fresh === 1 && r.friends > 0 && r.here === 0;
}

/**
 * Export RGPD : amis, demandes envoyées (le pseudo saisi, rien sur ce qu'il est devenu) et demandes reçues,
 * sans celles que le membre a refusées ni celles d'un membre bloqué, comme à l'écran. Pseudos seulement, jamais d'identifiant interne ni d'adresse.
 */
export async function friendsExport(db: Db, userId: string) {
  const rows = await db.all<{ mine: number; toHandle: string; handle: string | null; createdAt: number; acceptedAt: number | null }>(sql`
    SELECT f.from_id = ${userId} AS mine, f.to_handle AS toHandle, u.handle, f.created_at AS createdAt, f.accepted_at AS acceptedAt
    FROM friendships f LEFT JOIN "user" u ON u.id = CASE WHEN f.from_id = ${userId} THEN f.to_id ELSE f.from_id END
    WHERE (f.from_id = ${userId} OR f.to_id = ${userId})
      AND NOT (f.to_id = ${userId} AND f.accepted_at IS NULL AND (f.declined_at IS NOT NULL OR f.from_id IN (SELECT blocked_id FROM user_blocks WHERE blocker_id = ${userId})))
    ORDER BY f.created_at`);
  const at = (ms: number) => new Date(ms).toISOString();
  return {
    friends: rows.filter((r) => r.acceptedAt).map((r) => ({ handle: r.handle, since: at(r.acceptedAt!) })),
    friendRequestsSent: rows.filter((r) => !r.acceptedAt && r.mine).map((r) => ({ handle: r.toHandle, createdAt: at(r.createdAt) })),
    friendRequestsReceived: rows.filter((r) => !r.acceptedAt && !r.mine).map((r) => ({ handle: r.handle, createdAt: at(r.createdAt) })),
  };
}
