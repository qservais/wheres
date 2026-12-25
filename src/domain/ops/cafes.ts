// Opérations sur une fiche. Une nouvelle opération : l'écrire ici, l'ajouter à OPERATIONS et la documenter dans docs/gestion.md (tests/unit/ops-docs.test.ts le vérifie).
import { and, count, desc, eq, sql } from 'drizzle-orm';
import type { Db } from '../../db/client';
import { cafeMedia, cafes, CAFE_STATUS, cities, collectionItems, collections, countries, editRequests, openingHours } from '../../db/schema';
import { findDuplicates, OpsError, resolveCafe } from '../cafe-ops';
import { LISTED_STATUS } from '../cafes';
import { isClaimed } from '../claims';
import { todayInBrussels } from '../secret-stickers';
import { type Operation, type Patch, type Plan } from './engine';

export const need = (v: string | undefined, name: string) => { if (!v?.trim()) throw new OpsError(`--${name} est requis`); return v.trim(); };

/** Le jour en Belgique : la simulation et l'exécution d'un même jour écrivent la même ligne. */
export const today = (now: Date) => Date.parse(todayInBrussels(now));

/** Page de la fiche, et, si elle est tenue par son gérant, ce qu'il a écrit : l'opération devient sensible. */
export async function context(db: Db, cafe: typeof cafes.$inferSelect): Promise<Pick<Plan, 'sensitive' | 'pages' | 'held'> & { warnings: string[] }> {
  const [place, claimed] = await Promise.all([
    db.select({ city: cities.slug, country: countries.slug }).from(cities).innerJoin(countries, eq(countries.id, cities.countryId)).where(eq(cities.id, cafe.cityId)).get(),
    isClaimed(db, cafe.id),
  ]);
  const pages = place ? [`/fr/${place.country}/${place.city}/${cafe.slug}/`] : [];
  if (!claimed) return { pages, held: false, warnings: [] };
  const own = await db.select({ field: editRequests.field, value: editRequests.newValue }).from(editRequests).where(and(eq(editRequests.cafeId, cafe.id), eq(editRequests.status, 'approved'))).orderBy(desc(editRequests.createdAt)).limit(5);
  return { pages, held: true, sensitive: true, warnings: [`Fiche tenue par son gérant : préviens-le.${own.length ? ` Il a écrit : ${own.map((o) => `${o.field} = ${(o.value ?? 'vide').slice(0, 80)}`).join(' ; ')}.` : ''}`] };
}

const URL_OK = (v: string) => URL.canParse(v) && v.startsWith('https://') && !/\s/.test(v);
export const FIELDS: Record<string, { column: 'name' | 'website' | 'instagram' | 'facebook' | 'phone' | 'editorialFr'; raw: string; ok: (v: string) => boolean; why: string }> = {
  nom: { column: 'name', raw: 'name', ok: (v) => v.length <= 80 && !v.includes('—'), why: '80 caractères au plus' },
  site: { column: 'website', raw: 'website', ok: URL_OK, why: 'une adresse qui commence par https://' },
  instagram: { column: 'instagram', raw: 'instagram', ok: URL_OK, why: 'une adresse qui commence par https://' },
  facebook: { column: 'facebook', raw: 'facebook', ok: URL_OK, why: 'une adresse qui commence par https://' },
  telephone: { column: 'phone', raw: 'phone', ok: (v) => /^\+?[\d\s./()-]{6,25}$/.test(v), why: 'un numéro de téléphone' },
  texte: { column: 'editorialFr', raw: 'editorial_fr', ok: (v) => v.length >= 40 && v.length <= 2000 && !v.includes('—'), why: '40 à 2000 caractères, sans tiret cadratin' },
};

export const cafeChamp: Operation = {
  name: 'cafe champ', usage: `cafe champ --cafe <slug> --champ ${Object.keys(FIELDS).join('|')} --valeur "…"   (--valeur "" vide le champ, sauf nom et texte)`, options: ['cafe', 'champ', 'valeur'], sensitive: false,
  async plan(db, args) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), name = need(args.champ, 'champ'), f = Object.hasOwn(FIELDS, name) ? FIELDS[name] : null;
    if (!f) throw new OpsError(`Champ inconnu : ${name} (${Object.keys(FIELDS).join(', ')})`);
    if (args.valeur === undefined) throw new OpsError('--valeur est requis');
    const value = args.valeur.trim() || null;
    if (value ? !f.ok(value) : name === 'texte' || name === 'nom') throw new OpsError(`« ${name} » attend ${f.why}.`);
    const c = await context(db, cafe);
    return {
      action: 'cafe.set_field', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : ${name}`, payload: { champ: name },
      patches: [{ table: 'cafes', key: { id: cafe.id }, before: { [f.raw]: cafe[f.column] }, after: { [f.raw]: value } }], ...c, sensitive: !!c.sensitive || (name === 'nom' && cafe.status !== 'draft'),
    };
  },
};

const LABEL: Record<(typeof CAFE_STATUS)[number], string> = { draft: 'brouillon', to_verify: 'à vérifier', published: 'publié', temp_closed: 'fermé pour un temps', closed: 'fermé pour de bon' };

export const cafeStatut: Operation = {
  name: 'cafe statut', usage: `cafe statut --cafe <slug> --statut ${CAFE_STATUS.join('|')}`, options: ['cafe', 'statut'], sensitive: true,
  async plan(db, args, now) {
    const status = need(args.statut, 'statut') as (typeof CAFE_STATUS)[number];
    if (!CAFE_STATUS.includes(status)) throw new OpsError(`Statut invalide : ${status} (${CAFE_STATUS.join(', ')})`);
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe'));
    // La sélection de référence de la ville suit le statut : le passeport compte les mêmes cafés que le guide.
    const listed = (LISTED_STATUS as readonly string[]).includes(status);
    const [refs, inside, c] = await Promise.all([
      db.select({ id: collections.id, version: collections.version }).from(collections).where(and(eq(collections.kind, 'city_reference'), eq(collections.cityId, cafe.cityId))),
      db.select().from(collectionItems).where(eq(collectionItems.cafeId, cafe.id)),
      context(db, cafe),
    ]);
    const selection = refs.flatMap((r): Patch[] => {
      const there = inside.some((i) => i.collectionId === r.id && i.version === r.version);
      return there === listed ? [] : [{ table: 'collection_items', key: { collection_id: r.id, version: r.version, cafe_id: cafe.id }, before: listed ? null : {}, after: listed ? {} : null }];
    });
    const warnings = [...c.warnings];
    if (['draft', 'to_verify'].includes(cafe.status) && ['temp_closed', 'closed'].includes(status)) warnings.push('Ce café n’est pas affiché : ce statut mettrait sa page en ligne, comme fermé.');
    if (status === 'published' && cafe.status !== 'published') {
      const [photos, hours, twins] = await Promise.all([
        db.select({ n: count() }).from(cafeMedia).where(and(eq(cafeMedia.cafeId, cafe.id), eq(cafeMedia.status, 'active'))).get(),
        db.select({ n: count() }).from(openingHours).where(eq(openingHours.cafeId, cafe.id)).get(),
        findDuplicates(db, cafe),
      ]);
      if (!photos?.n) warnings.push('Aucune photo.');
      if (!hours?.n) warnings.push('Aucun horaire.');
      if (!cafe.editorialFr) warnings.push('Aucun texte.');
      if (!cafe.quartier) warnings.push('Aucun quartier.');
      if (twins.length) warnings.push(`Doublon probable : ${twins.map((t) => t.slug).join(', ')}.`);
    }
    const effects = ['Visites, stickers, woffees, avis et favoris ne changent pas.'];
    if (selection.length) effects.push(listed ? 'Le café compte dans la progression de la ville.' : 'Le café ne compte plus dans la progression de la ville.');
    if (status === 'published' && !cafe.guidePublishedAt) effects.push('Première publication : la date reste, même après une annulation (elle sert au badge « Nouveau ! »).');
    return {
      action: 'cafe.set_status', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : ${LABEL[cafe.status]} → ${LABEL[status]}`, payload: { from: cafe.status, to: status },
      patches: [{ table: 'cafes', key: { id: cafe.id }, before: { status: cafe.status }, after: { status } }, ...selection],
      also: status === 'published' ? [sql`UPDATE cafes SET guide_published_at = coalesce(guide_published_at, ${+now}) WHERE id = ${cafe.id}`] : [], effects, ...c, warnings,
    };
  },
};
