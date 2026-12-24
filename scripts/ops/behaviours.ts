// Habitudes des membres, en lecture seule : des nombres de membres par comportement, pour repérer ce qui mérite un sticker.
// Aucun identifiant ne sort. Un groupe de moins de cinq membres, ou son complément, n'a pas de chiffre : il désignerait quelqu'un.
import { sql } from 'drizzle-orm';
import type { Db } from '../../src/db/client';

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

export async function behaviours(db: Db) {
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
  return { membres: total, report, economie: Object.fromEntries(flows.map((f) => [f.reason, f.members < MIN_GROUP ? 'masqué (groupe trop petit)' : `${f.amount} woffees en ${f.n} écritures`])) };
}
