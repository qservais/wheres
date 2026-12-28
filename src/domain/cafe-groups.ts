// Enseignes multi-adresses : regroupement d'AFFICHAGE seulement (Explorer, fiche café).
// Chaque adresse reste un café distinct pour visites, scores, badges, stickers, progression : ne jamais compter par groupe.
import { eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafeGroupMembers, cafeGroups } from '../db/schema';

export type CafeGroup = { id: string; slug: string; name: string; cityId: string };

/** Groupe de chaque café groupé (cafés sans groupe absents de la map). */
export async function groupsOf(db: Db): Promise<Map<string, CafeGroup>> {
  // Toute la table (quelques enseignes) : aucune liste d'identifiants à lier, et la lecture part sans attendre celle des cafés.
  const rows = await db.select({ cafeId: cafeGroupMembers.cafeId, id: cafeGroups.id, slug: cafeGroups.slug, name: cafeGroups.name, cityId: cafeGroups.cityId })
    .from(cafeGroupMembers).innerJoin(cafeGroups, eq(cafeGroups.id, cafeGroupMembers.groupId));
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

/** Toutes les adresses listées de la maison d'un café, la sienne comprise, par nom ; vide s'il est seul. */
export function addressesOf<T extends { id: string; name: string }>(cafe: T, city: T[], groups: Map<string, CafeGroup>): T[] {
  const group = groups.get(cafe.id), siblings = group ? city.filter((o) => o.id !== cafe.id && groups.get(o.id)?.id === group.id) : [];
  return siblings.length ? [cafe, ...siblings].sort((a, b) => a.name.localeCompare(b.name, 'fr')) : [];
}

/** « 1/2 visitées » : adresses visitées de l'enseigne, chacune comptée à part. */
export const visitedCount = (members: { id: string }[], visited: Set<string>) => members.filter((m) => visited.has(m.id)).length;
