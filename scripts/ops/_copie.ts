/** Table → colonnes copiées. Une colonne absente d'ici ne quitte pas la production. `cle` : la table est mise à jour en place (d'autres lignes en dépendent) ; sinon elle est remplacée. */
export const COPIE: Record<string, { colonnes: string[]; cle?: string }> = {
  countries: { colonnes: ['id', 'slug', 'name_fr', 'currency', 'status'], cle: 'id' },
  cities: { colonnes: ['id', 'country_id', 'slug', 'name_fr', 'lat', 'lon', 'intro_fr', 'method_fr', 'status', 'updated_at'], cle: 'id' },
  cafes: { colonnes: ['id', 'city_id', 'slug', 'name', 'address', 'postal_code', 'quartier', 'lat', 'lon', 'coords_source', 'website', 'instagram', 'facebook', 'phone', 'specialties', 'tags', 'price_note', 'menu', 'editorial_fr', 'editorial_author', 'status', 'verified_at', 'guide_published_at', 'institution_at', 'popular_suppressed_at', 'created_at', 'updated_at'], cle: 'id' },
  opening_hours: { colonnes: ['cafe_id', 'weekday', 'opens', 'closes', 'source', 'verified_at'] },
  opening_exceptions: { colonnes: ['id', 'cafe_id', 'date', 'closed', 'opens', 'closes', 'source', 'status'] },
  field_sources: { colonnes: ['cafe_id', 'field', 'source_url', 'source_type', 'verified_at'] },
  cafe_media: { colonnes: ['id', 'cafe_id', 'r2_key', 'source_url', 'author', 'platform', 'retrieved_at', 'alt_fr', 'status', 'position', 'focal_x', 'focal_y', 'rights', 'erased'], cle: 'id' },
  cafe_groups: { colonnes: ['id', 'city_id', 'slug', 'name', 'created_at'], cle: 'id' },
  cafe_group_members: { colonnes: ['cafe_id', 'group_id'] },
  collections: { colonnes: ['id', 'slug', 'kind', 'city_id', 'version', 'title_fr'], cle: 'id' },
  collection_items: { colonnes: ['collection_id', 'version', 'cafe_id'] },
};

/** Lignes à copier. Le nom d'un membre ou d'un gérant reste en production. */
const lignes = async (from: D1Database, table: string) => (await from.prepare(`SELECT ${COPIE[table].colonnes.map((c) => (table === 'cafe_media' && c === 'author' ? "CASE platform WHEN 'membre' THEN 'Un membre du guide' WHEN 'owner' THEN 'Le café' ELSE author END AS author" : c)).join(', ')} FROM ${table}`).all<Record<string, unknown>>()).results;
export async function lire(from: D1Database) { const out: Record<string, unknown[]> = {}; for (const t of Object.keys(COPIE)) out[t] = await lignes(from, t); return out; }

export async function copier(from: D1Database, to: D1Database) {
  const out: Record<string, number> = {};
  for (const [table, { colonnes, cle }] of Object.entries(COPIE)) {
    const results = await lignes(from, table);
    const insert = `INSERT INTO ${table} (${colonnes.join(', ')}) VALUES (${colonnes.map(() => '?').join(', ')})${cle ? ` ON CONFLICT(${cle}) DO UPDATE SET ${colonnes.filter((c) => c !== cle).map((c) => `${c} = excluded.${c}`).join(', ')}` : ''}`;
    const writes = [...(cle ? [] : [to.prepare(`DELETE FROM ${table}`)]), ...results.map((r) => to.prepare(insert).bind(...colonnes.map((c) => r[c] ?? null)))];
    if (writes.length) await to.batch(writes);
    out[table] = results.length;
  }
  return out;
}
