// Enseignes multi-adresses : regroupement d'AFFICHAGE seulement (Explorer, fiche café).
// Chaque adresse reste un café distinct pour visites, scores, badges, stickers, progression : ne jamais compter par groupe.
import { eq, inArray } from 'drizzle-orm';
import { chunks, type Db } from '../db/client';
import { cafeGroupMembers, cafeGroups } from '../db/schema';

export type CafeGroup = { id: string; slug: string; name: string; cityId: string };

/** Groupe de chaque café groupé (cafés sans groupe absents de la map). */
export async function groupsOf(db: Db, cafeIds?: string[]): Promise<Map<string, CafeGroup>> {
  const rows = (await Promise.all((cafeIds ? chunks(cafeIds) : [undefined]).map((part) =>
    db.select({ cafeId: cafeGroupMembers.cafeId, id: cafeGroups.id, slug: cafeGroups.slug, name: cafeGroups.name, cityId: cafeGroups.cityId })
      .from(cafeGroupMembers).innerJoin(cafeGroups, eq(cafeGroups.id, cafeGroupMembers.groupId))
      .where(part && inArray(cafeGroupMembers.cafeId, part))))).flat();
  return new Map(rows.map(({ cafeId, ...g }) => [cafeId, g]));
}

export type Brand<T> = { key: string; group: CafeGroup | null; members: T[] };

/**
 * Une entrée par enseigne, dans l'ordre de la première adresse rencontrée. Clé = groupe + ville :
 * deux villes ne fusionnent jamais, même si la donnée était fausse.
 */
export function groupByBrand<T extends { id: string; citySlug: string }>(list: T[], groups: Map<string, CafeGroup>): Brand<T>[] {
  const out = new Map<string, Brand<T>>();
  for (const c of list) {
    const g = groups.get(c.id) ?? null;
    const key = g ? `${g.id}|${c.citySlug}` : c.id;
    const b = out.get(key) ?? { key, group: g, members: [] };
    b.members.push(c);
    out.set(key, b);
  }
  return [...out.values()];
}

/** « 1/2 visitées » : adresses visitées de l'enseigne, chacune comptée à part. */
export const visitedCount = (members: { id: string }[], visited: Set<string>) => members.filter((m) => visited.has(m.id)).length;
