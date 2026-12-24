#!/usr/bin/env node
// Seed Liège : data/liege/*.json → migrations/seed/liege.sql (idempotent, rejouable).
//   node scripts/seed-liege.mjs            # génère le SQL (utilise data/liege/media.json s'il existe)
//   node scripts/seed-liege.mjs --photos   # télécharge d'abord les photos vers R2 LOCAL (wrangler --local)
// Puis : npx wrangler d1 execute DB --local --file migrations/seed/liege.sql
// La partie « pure » (buildSeedStatements / buildSeedSql) est testée dans tests/unit/seed.test.ts.

export const EDITORIAL_AUTHOR = "La rédaction Where's Coffee?";
const DAY = '2026-12-20';
const NOW = Date.parse(`${DAY}T12:00:00Z`);

export const COUNTRY = { slug: 'belgique', nameFr: 'Belgique', currency: 'EUR' };
export const CITY = {
  slug: 'liege', nameFr: 'Liège', lat: 50.6326, lon: 5.5797,
  introFr: [
    "Du centre historique aux Guillemins, Liège compte aujourd'hui des torréfacteurs qui travaillent sur place, des bars de spécialité qui indiquent l'origine de leurs grains, des adresses à brunch et des comptoirs à matcha, à côté des cafés de quartier.",
  ].join('\n\n'),
  methodFr: [
    "Les fiches s'appuient sur des sources ouvertes et officielles : OpenStreetMap (données ODbL) pour l'emplacement, les sites et réseaux sociaux officiels des établissements pour l'offre et les horaires, la presse et les guides locaux (ELLE Belgique, European Coffee Trip, office du tourisme) pour recouper. Aucune donnée n'est copiée depuis Google.",
    "Nous retenons les lieux où le café est au centre de l'offre : coffee shops, bars de spécialité, torréfacteurs avec comptoir, et quelques cafés de quartier cités par la presse. Les textes décrivent ce que chaque adresse annonce et ce que les sources rapportent ; ils ne reposent pas sur une dégustation de notre part.",
    "Une fiche marquée « Informations à confirmer » s'appuie sur trop peu de sources récentes : elle reste visible, mais vérifie avant de te déplacer. Une erreur, une fermeture ? Écris à contact@wheres.coffee.",
  ].join('\n\n'),
};

// ── IDs stables : ULID au temps fixe du recensement + 16 caractères dérivés de la clé (rejouable sans casser les FK).
const B32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
function fnv(str, seed) {
  let h = 0x811c9dc5 ^ seed;
  for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 0x01000193) >>> 0; }
  return h >>> 0;
}
export function stableId(key) {
  let t = '';
  for (let i = 0, n = NOW; i < 10; i++, n = Math.floor(n / 32)) t = B32[n % 32] + t;
  let r = '';
  for (let s = 0; s < 4; s++) { let h = fnv(key, s * 7919); for (let i = 0; i < 4; i++, h >>>= 5) r += B32[h % 32]; }
  return t + r;
}

// ── Normalisation
const WORDS = {
  the: 'thé', cafe: 'café', patisserie: 'pâtisserie', teletravail: 'télétravail', torrefaction: 'torréfaction',
  'petit-dejeuner': 'petit-déjeuner', litteraire: 'littéraire', equitable: 'équitable', velo: 'vélo', musee: 'musée', a: 'à',
};
export const prettySpecialty = (s) => s.split(' ').map((w) => WORDS[w] ?? w).join(' ');

/** Ce que le lieu annonce lui-même pour y travailler (relevé sourcé) : 'travail' (se présente comme un lieu où travailler), 'wifi', 'prises'. */
const workOf = (c) => c.indices_teletravail_terrasse_accessibilite_chiens?.teletravail?.annonce ?? [];
/** Spécialités en base : celles du relevé, plus « télétravail » quand le lieu se présente comme un endroit où travailler (jamais affiché dans « On y trouve », lu par la page « travailler »). */
export const specialtiesOf = (c) => [...new Set([...c.specialites, ...(workOf(c).includes('travail') ? ['teletravail'] : [])])].map(prettySpecialty);

/** Tags de filtre (slugs stables) dérivés des spécialités et indices sourcés. */
export function tagsOf(c) {
  const sp = new Set(c.specialites);
  const ind = c.indices_teletravail_terrasse_accessibilite_chiens ?? {};
  const tags = [];
  if (sp.has('specialty coffee')) tags.push('specialty');
  if (sp.has('torrefaction maison')) tags.push('torrefaction');
  if (sp.has('filtre V60')) tags.push('filtre');
  if (sp.has('matcha') || sp.has('hojicha')) tags.push('matcha');
  if (sp.has('brunch')) tags.push('brunch');
  if ([...sp].some((s) => s.startsWith('patisserie'))) tags.push('patisserie');
  // Le tag (pastille, filtre, rubrique « Wi-Fi et prises annoncés par le lieu ») demande le Wi-Fi annoncé : un lieu qui dit seulement qu'on peut y travailler ne le reçoit pas.
  if (workOf(c).includes('wifi')) tags.push('teletravail');
  if (sp.has('terrasse') || ind.terrasse) tags.push('terrasse');
  if (ind.chiens) tags.push('chiens');
  return tags;
}

const q = (v) => (v === null || v === undefined ? 'NULL' : typeof v === 'number' ? String(v) : `'${String(v).replace(/'/g, "''")}'`);
const insert = (table, row, conflict) => {
  const cols = Object.keys(row);
  const upd = conflict ? ` ON CONFLICT(${conflict}) DO UPDATE SET ${cols.filter((c) => !conflict.split(',').includes(c) && c !== 'created_at').map((c) => `${c}=excluded.${c}`).join(', ')}` : '';
  return `INSERT INTO ${table} (${cols.join(', ')}) VALUES (${cols.map((c) => q(row[c])).join(', ')})${upd}`;
};
const ms = (d) => Date.parse(`${d}T12:00:00Z`);
/** Fiche touchée par un gérant (droit accordé ou demande de modification) : le seed ne réécrit plus ses faits. */
const touched = (id) => `(EXISTS (SELECT 1 FROM business_managers WHERE cafe_id = ${q(id)}) OR EXISTS (SELECT 1 FROM edit_requests WHERE cafe_id = ${q(id)}) OR ${helped(id, ['hours', 'address', 'attribute', 'closure', 'other'])})`;
/** Fiche corrigée grâce à un membre (proposition acceptée par la rédaction) : mêmes égards, pastilles et spécialités comprises. */
const helped = (id, kinds) => `EXISTS (SELECT 1 FROM contributions WHERE cafe_id = ${q(id)} AND status = 'accepted' AND kind IN (${kinds.map(q).join(', ')}))`;
/** INSERT … SELECT qui ne fait rien si `cond` est vraie ou si la ligne existe déjà. */
const insertUnless = (table, row, cond) => {
  const cols = Object.keys(row);
  return `INSERT INTO ${table} (${cols.join(', ')}) SELECT ${cols.map((c) => q(row[c])).join(', ')} WHERE NOT ${cond} ON CONFLICT DO NOTHING`;
};

/**
 * @param candidats contenu de data/liege/candidats.json
 * @param selection { slugs: string[], a_confirmer?: string[] }
 * @param opts { media?: Record<slug, {n, r2_key, source_url, author, platform, retrieved_at}[]>, hours?: Record<slug, [number[], string, string][]> }
 * @returns string[] une instruction SQL par élément (sans point-virgule)
 */
export function buildSeedStatements(candidats, selection, { media = {}, hours = {}, menus = {} } = {}) {
  const sel = new Set(selection.slugs);
  const toConfirm = new Set(selection.a_confirmer ?? []);
  const countryId = stableId('country:belgique');
  const cityId = stableId('city:belgique/liege');
  const out = [];

  out.push(insert('countries', { id: countryId, slug: COUNTRY.slug, name_fr: COUNTRY.nameFr, currency: COUNTRY.currency, status: 'published' }, 'id'));
  out.push(insert('cities', {
    id: cityId, country_id: countryId, slug: CITY.slug, name_fr: CITY.nameFr, lat: CITY.lat, lon: CITY.lon,
    status: 'published', intro_fr: CITY.introFr, method_fr: CITY.methodFr, updated_at: NOW,
  }, 'id'));

  for (const c of candidats) {
    const id = stableId(`cafe:liege/${c.slug}`);
    const isPub = sel.has(c.slug);
    const cafeRow = {
      id, city_id: cityId, slug: c.slug, name: c.nom, address: c.adresse, postal_code: c.code_postal ?? null, quartier: c.quartier ?? null,
      lat: c.lat, lon: c.lon, coords_source: c.source_coords ?? null,
      website: c.site ?? null, instagram: c.instagram ?? null, facebook: c.facebook ?? null, phone: c.telephone ?? null,
      specialties: JSON.stringify(specialtiesOf(c)), tags: JSON.stringify(tagsOf(c)),
      price_note: null, menu: menus[c.slug] ? JSON.stringify(menus[c.slug]) : null, editorial_fr: c.resume_factuel ?? null, editorial_author: c.resume_factuel ? EDITORIAL_AUTHOR : null,
      status: isPub ? 'published' : 'draft',
      // verified_at NULL = « Informations à confirmer » (fiches a_confirmer de la sélection).
      verified_at: toConfirm.has(c.slug) ? null : ms(DAY),
      created_at: NOW, updated_at: NOW,
    };
    // Rejouable sans écraser le travail fait après le lancement : fiche touchée par un gérant → seuls texte éditorial,
    // spécialités, tags et quartier changent ; statut closed / temp_closed posé par set-status conservé.
    const upd = Object.keys(cafeRow).filter((c) => c !== 'id' && c !== 'created_at')
      .map((c) => (c === 'status' ? "status = CASE WHEN cafes.status IN ('closed', 'temp_closed') THEN cafes.status ELSE excluded.status END" : `${c} = excluded.${c}`));
    out.push(`${insert('cafes', cafeRow)} ON CONFLICT(id) DO UPDATE SET ${upd.join(', ')} WHERE NOT ${touched(id)}`);
    out.push(`UPDATE cafes SET editorial_fr = ${q(cafeRow.editorial_fr)}, editorial_author = ${q(cafeRow.editorial_author)}, ${['specialties', 'tags'].map((c) => `${c} = CASE WHEN ${helped(id, ['attribute'])} THEN ${c} ELSE ${q(cafeRow[c])} END`).join(', ')}, quartier = ${q(cafeRow.quartier)} WHERE id = ${q(id)}`);

    // Sources et horaires : rechargés seulement si la fiche n'est pas touchée. Médias : jamais effacés (un retrait ops reste retiré).
    for (const t of ['field_sources', 'opening_hours']) out.push(`DELETE FROM ${t} WHERE cafe_id = ${q(id)} AND NOT ${touched(id)}`);
    const seen = new Set();
    for (const s of c.sources) {
      const field = /openstreetmap|geocodage/i.test(s.type) ? 'coords' : 'fiche';
      if (seen.has(field + s.url)) continue;
      seen.add(field + s.url);
      out.push(insertUnless('field_sources', { cafe_id: id, field, source_url: s.url, source_type: s.type, verified_at: ms(s.consulte_le) }, touched(id)));
    }
    const w = c.indices_teletravail_terrasse_accessibilite_chiens?.teletravail;
    if (w) out.push(insertUnless('field_sources', { cafe_id: id, field: 'teletravail', source_url: w.source, source_type: w.type, verified_at: ms(w.date) }, touched(id)));
    const h = c.horaires_officiels;
    if (h && hours[c.slug]) {
      out.push(insertUnless('field_sources', { cafe_id: id, field: 'horaires', source_url: h.source, source_type: 'horaires officiels', verified_at: ms(h.date) }, touched(id)));
      for (const [days, opens, closes] of hours[c.slug]) {
        for (const d of days) out.push(insertUnless('opening_hours', { cafe_id: id, weekday: d, opens, closes, source: h.source, verified_at: ms(h.date) }, touched(id)));
      }
    }
    for (const m of media[c.slug] ?? []) {
      out.push(insert('cafe_media', {
        id: stableId(`media:${m.r2_key}`), cafe_id: id, r2_key: m.r2_key, source_url: m.source_url, author: m.author,
        platform: m.platform, retrieved_at: ms(m.retrieved_at), alt_fr: m.alt ?? (m.platform === m.author ? `Devanture de ${c.nom}` : `Photo publiée par ${m.author} (${m.platform})`), status: 'active', position: m.n,
      }) + ' ON CONFLICT(id) DO UPDATE SET position = excluded.position');
    }
  }

  const collId = stableId('collection:liege-reference');
  out.push(insert('collections', { id: collId, slug: 'liege-reference', kind: 'city_reference', city_id: cityId, version: 1, title_fr: 'Liège : sélection de référence' }, 'id'));
  // La sélection de référence compte les cafés listés tels qu'ils sont en base après ce seed, pas les slugs du fichier : un café fermé
  // par set-status ou publié par publish-cafe y est à sa place, et le passeport (« 3 / 37 ») compte les mêmes cafés que le guide.
  out.push(`DELETE FROM collection_items WHERE collection_id = ${q(collId)} AND version = 1`);
  out.push(`INSERT INTO collection_items (collection_id, version, cafe_id) SELECT ${q(collId)}, 1, id FROM cafes WHERE city_id = ${q(cityId)} AND status IN ('published', 'temp_closed')`);
  return out;
}

/** Arrête le chargement sur une base déjà gérée en direct (production depuis le 24/12/2026) : le rejouer effacerait des corrections. */
export const SEED_GUARD = `-- Une base déjà gérée en direct ne se recharge pas depuis ce fichier : cette ligne arrête tout avant la première écriture.\nSELECT CASE WHEN EXISTS (SELECT 1 FROM audit_log WHERE entity = 'cafe') THEN json('base deja geree : ne pas rejouer le seed') END;\n`;
export const buildSeedSql = (candidats, selection, opts) =>
  `-- Généré par scripts/seed-liege.mjs, ne pas éditer à la main.\n${SEED_GUARD}${buildSeedStatements(candidats, selection, opts).join(';\n')};\n`;

// ── CLI (Node uniquement)
async function main() {
  const { readFile, writeFile, mkdir, mkdtemp, rm } = await import('node:fs/promises');
  const { existsSync } = await import('node:fs');
  const { execFileSync } = await import('node:child_process');
  const path = await import('node:path');
  const os = await import('node:os');
  const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
  const dataDir = path.join(root, 'data/liege');
  const read = async (f) => JSON.parse(await readFile(path.join(dataDir, f), 'utf8'));
  const candidats = await read('candidats.json');
  const selection = await read('selection.json');
  const { _note, ...hours } = await read('horaires.json');
  const mediaPath = path.join(dataDir, 'media.json');
  let media = existsSync(mediaPath) ? await read('media.json') : {};
  const menus = existsSync(path.join(dataDir, 'menus.json')) ? await read('menus.json') : {};

  if (process.argv.includes('--photos')) {
    // media.json contient des photos ajoutées à la main (Instagram, devantures) : --photos les effacerait.
    if (existsSync(mediaPath)) throw new Error('media.json existe déjà : --photos le réécrirait. Supprimez-le d’abord si c’est voulu.');
    const sharp = (await import('sharp')).default;
    const tmp = await mkdtemp(path.join(os.tmpdir(), 'wc-photos-'));
    media = {};
    for (const c of candidats) {
      let n = 0;
      for (const p of c.photos_candidates) {
        if (!p.url_image) continue;
        try {
          const res = await fetch(p.url_image, { headers: { 'user-agent': 'WheresCoffeeBot/1.0 (+https://wheres.coffee)' }, redirect: 'follow' });
          const type = res.headers.get('content-type') ?? '';
          if (!res.ok || !type.startsWith('image/')) throw new Error(`${res.status} ${type}`);
          const buf = Buffer.from(await res.arrayBuffer());
          const webp = await sharp(buf).rotate().resize({ width: 1200, height: 1200, fit: 'inside', withoutEnlargement: true }).webp({ quality: 80 }).toBuffer();
          n += 1;
          const key = `cafes/${stableId(`cafe:liege/${c.slug}`)}/${n}.webp`;
          const file = path.join(tmp, `${c.slug}-${n}.webp`);
          await writeFile(file, webp);
          // R2 LOCAL uniquement : jamais le bucket distant depuis ce script.
          execFileSync('npx', ['wrangler', 'r2', 'object', 'put', `wheres-coffee-media/${key}`, '--local', '--file', file, '--content-type', 'image/webp'], { cwd: root, stdio: 'pipe' });
          (media[c.slug] ??= []).push({ n, r2_key: key, source_url: p.url_page_source, image_url: p.url_image, author: p.auteur_compte, platform: p.plateforme, retrieved_at: DAY });
          console.log(`✓ ${c.slug} → ${key}`);
        } catch (e) {
          console.warn(`✗ ${c.slug} ${p.url_image} : ${e.message}`);
        }
      }
    }
    await rm(tmp, { recursive: true, force: true });
    await writeFile(mediaPath, JSON.stringify(media, null, 1) + '\n');
  }

  const out = path.join(root, 'migrations/seed/liege.sql');
  await mkdir(path.dirname(out), { recursive: true });
  await writeFile(out, buildSeedSql(candidats, selection, { media, hours, menus }));
  console.log(`SQL écrit : ${path.relative(root, out)}`);
}

if (typeof process !== 'undefined' && process.argv?.[1] && new URL(import.meta.url).pathname === process.argv[1]) {
  main().catch((e) => { console.error(e); process.exit(1); });
}
