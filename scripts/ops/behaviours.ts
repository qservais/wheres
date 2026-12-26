// Habitudes des membres, en lecture seule : des nombres de membres par comportement, pour repérer ce qui mérite un sticker.
// Aucun identifiant ne sort. Un groupe de moins de cinq membres, ou son complément, n'a pas de chiffre : il désignerait quelqu'un.
import { sql } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { todayInBrussels } from '../../src/domain/secret-stickers';

export const MIN_GROUP = 5;
/** Une ligne par comportement : une requête qui rend les `user_id` concernés. */
const BEHAVIOURS: [theme: string, label: string, ids: string][] = [
  ['habitudes', 'a noté une visite', 'SELECT user_id FROM visits'],
  ['habitudes', 'a rempli des visites passées', 'SELECT user_id FROM visits WHERE retro IS NOT NULL'],
  ['habitudes', 'a confirmé une visite sur place', "SELECT user_id FROM visits WHERE confirmation = 'confirmed'"],
  ['habitudes', 'dit ce qu’il a bu', 'SELECT user_id FROM visits WHERE drink IS NOT NULL'],
  ['habitudes', 'écrit des notes privées', 'SELECT user_id FROM visits WHERE note_private IS NOT NULL'],
  ['habitudes', 'ajoute des photos', 'SELECT user_id FROM visits WHERE photo_r2_key IS NOT NULL'],
  ['habitudes', 'deux cafés le même jour', 'SELECT user_id FROM visits WHERE retro IS NULL GROUP BY user_id, visited_on HAVING count(DISTINCT cafe_id) >= 2'],
  ['habitudes', 'surtout le week-end (3 visites au moins)', "SELECT user_id FROM visits WHERE retro IS NULL GROUP BY user_id HAVING count(*) >= 3 AND sum(strftime('%w', visited_on) IN ('0','6')) * 2 > count(*)"],
  ['fidélité', 'revient au même café', 'SELECT user_id FROM visits WHERE retro IS NULL GROUP BY user_id, cafe_id HAVING count(DISTINCT visited_on) >= 2'],
  ['fidélité', 'cinq jours au même café', 'SELECT user_id FROM visits WHERE retro IS NULL GROUP BY user_id, cafe_id HAVING count(DISTINCT visited_on) >= 5'],
  ['fidélité', 'fidèle à une même boisson (3 fois)', 'SELECT user_id FROM visits WHERE drink IS NOT NULL GROUP BY user_id, drink HAVING count(*) >= 3'],
  ['retours', 'a ouvert le site sur 31 jours', 'SELECT user_id FROM activity_days'],
  ['retours', 'l’a ouvert deux jours ou plus', 'SELECT user_id FROM activity_days GROUP BY user_id HAVING count(*) >= 2'],
  ['retours', 'l’a ouvert sept jours ou plus', 'SELECT user_id FROM activity_days GROUP BY user_id HAVING count(*) >= 7'],
  ['exploration', 'trois cafés différents', 'SELECT user_id FROM visits GROUP BY user_id HAVING count(DISTINCT cafe_id) >= 3'],
  ['exploration', 'dix cafés différents', 'SELECT user_id FROM visits GROUP BY user_id HAVING count(DISTINCT cafe_id) >= 10'],
  ['exploration', 'trois quartiers différents', 'SELECT v.user_id FROM visits v JOIN cafes c ON c.id = v.cafe_id GROUP BY v.user_id HAVING count(DISTINCT c.quartier) >= 3'],
  ['exploration', 'garde des cafés à visiter', 'SELECT user_id FROM favorite_adds'],
  ['exploration', 'visite un café gardé avant', 'SELECT v.user_id FROM visits v JOIN favorite_adds f ON f.user_id = v.user_id AND f.cafe_id = v.cafe_id WHERE v.retro IS NULL AND v.created_at > f.first_added_at'],
  ['exploration', 'écrit des avis', 'SELECT user_id FROM reviews'],
  ['exploration', 'propose des corrections', 'SELECT user_id FROM contributions WHERE user_id IS NOT NULL'],
  ['stickers', 'a un sticker', 'SELECT user_id FROM user_badges'],
  ['stickers', 'a dix stickers', 'SELECT user_id FROM user_badges GROUP BY user_id HAVING count(*) >= 10'],
  ['stickers', 'en a acheté un en boutique', 'SELECT user_id FROM sticker_purchases'],
  ['woffees', 'a gagné des woffees', 'SELECT user_id FROM woffee_ledger WHERE amount > 0'],
  ['woffees', 'en a dépensé', 'SELECT user_id FROM woffee_ledger WHERE amount < 0'],
  ['woffees', 'garde 200 woffees ou plus sans rien dépenser', 'SELECT user_id FROM woffee_ledger GROUP BY user_id HAVING sum(amount) >= 200 AND min(amount) >= 0'],
];

/** Retour à 14 jours : parmi les membres dont le premier tampon a 14 jours complets de recul, la part qui a tamponné un autre jour entre J+1 et J+14.
 *  Une visite notée ne compte pas, deux tampons le même jour non plus, et un membre compte une fois. `jours` borne la cohorte aux derniers premiers tampons mesurables. */
async function compte(db: Db, today: string, jours?: number) {
  return (await db.get<{ base: number; revenus: number; tampons: number; anciens: number }>(sql`
    WITH t AS (SELECT DISTINCT user_id, visited_on d FROM visits WHERE confirmation = 'confirmed' AND user_id IN (SELECT id FROM user WHERE role = 'user')),
      f AS (SELECT user_id, min(d) d0 FROM t GROUP BY user_id),
      m AS (SELECT * FROM f WHERE d0 <= date(${today}, '-15 day')),
      c AS (SELECT * FROM m WHERE ${jours ?? null} IS NULL OR d0 > date(${today}, '-15 day', '-' || ${jours ?? 0} || ' day'))
    SELECT (SELECT count(*) FROM c) base, (SELECT count(*) FROM f) tampons, (SELECT count(*) FROM m) anciens,
      (SELECT count(*) FROM c WHERE EXISTS (SELECT 1 FROM t WHERE t.user_id = c.user_id AND t.d > c.d0 AND t.d <= date(c.d0, '+14 day'))) revenus`))!;
}
const petit = (n: number) => n > 0 && n < MIN_GROUP;
function lire({ base, revenus, tampons, anciens }: Awaited<ReturnType<typeof compte>>, today: string) {
  if (!tampons) return 'non mesurable (aucun tampon)';
  // Un premier tampon posé aujourd'hui a ses 14 jours complets dans 15 jours : la date ne dit rien d'un membre.
  if (!anciens) return `non mesurable (aucun premier tampon avec 14 jours de recul, à réévaluer au plus tard le ${new Date(Date.parse(today) + 15 * 864e5).toISOString().slice(0, 10)})`;
  if (!base) return 'non mesurable (aucun premier tampon dans la période)';
  if (base < MIN_GROUP || petit(revenus) || petit(base - revenus)) return 'masqué (groupe trop petit)';
  return `${revenus} sur ${base} (${Math.round((revenus / base) * 100)} %)`;
}
export const retour14 = async (db: Db, today: string, jours?: number) => lire(await compte(db, today, jours), today);

/** Les deux lectures du rapport. La seconde est masquée si la soustraire de la première désignait un petit groupe. */
export async function retour14Jours(db: Db, today: string) {
  const [tout, recent] = [await compte(db, today), await compte(db, today, 28)], [a, b] = [lire(tout, today), lire(recent, today)];
  const revenus = tout.revenus - recent.revenus, autres = tout.base - recent.base - revenus;
  const fuite = /^\d/.test(a) && /^\d/.test(b) && (petit(revenus) || petit(autres));
  return { 'depuis le début': a, 'premiers tampons des 28 derniers jours mesurables': fuite ? 'masqué (trop proche du total)' : b };
}

export async function behaviours(db: Db, today = todayInBrussels()) {
  const { total } = (await db.get<{ total: number }>(sql`SELECT count(*) total FROM user WHERE role = 'user'`))!;
  const report: Record<string, Record<string, string>> = {};
  for (const [theme, label, ids] of BEHAVIOURS) {
    const { n } = (await db.get<{ n: number }>(sql`SELECT count(*) n FROM user WHERE role = 'user' AND id IN (${sql.raw(ids)})`))!;
    // Le complément compte aussi : « tous sauf un » désigne ce membre.
    const hidden = (n > 0 && n < MIN_GROUP) || (n < total && total - n < MIN_GROUP);
    (report[theme] ??= {})[label] = hidden ? 'masqué (groupe trop petit)' : `${n} (${total ? Math.round((n / total) * 100) : 0} %)`;
  }
  // Économie : une source n'est chiffrée que si cinq membres au moins y ont touché.
  const flows = await db.all<{ reason: string; members: number; n: number; amount: number }>(sql`SELECT reason, count(DISTINCT user_id) members, count(*) n, sum(amount) amount
    FROM woffee_ledger WHERE user_id IN (SELECT id FROM user WHERE role = 'user') GROUP BY reason ORDER BY reason`);
  return { membres: total, report, retour14Jours: await retour14Jours(db, today), economie: Object.fromEntries(flows.map((f) => [f.reason, f.members < MIN_GROUP ? 'masqué (groupe trop petit)' : `${f.amount} woffees en ${f.n} écritures`])) };
}
