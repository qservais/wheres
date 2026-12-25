// Préparer un café qui n'est pas encore au guide : un brouillon invisible, jamais une page. La publication passe par « cafe statut ».
import { and, eq, or } from 'drizzle-orm';
import { cafes, cities } from '../../db/schema';
import { haversineMeters } from '../../lib/geo';
import { ligatures, normalizeName, OpsError } from '../cafe-ops';
import { fold } from '../cafes';
import { streetKey } from '../contributions';
import { FIELDS, need, today } from './cafes';
import type { Operation, Patch } from './engine';
import { known, mapLink, place, source, SOURCE_TYPE, yes } from './fiches';

type Cafe = typeof cafes.$inferSelect;
const SHARED = ['instagram.com', 'facebook.com', 'linktr.ee', 'tiktok.com', 'linkin.bio', 'google.com'];
/** Un site ou un compte, sous une forme comparable. L'accueil d'un service partagé ne désigne personne. */
function account(v: string | null | undefined) {
  if (!v || !URL.canParse(v)) return null;
  const u = new URL(v), host = u.hostname.replace(/^(www|m)\./, ''), path = u.pathname.replace(/\/+$/, '');
  return !path && SHARED.includes(host) ? null : `${host}${path}${path === '/profile.php' ? `?${u.searchParams.get('id')}` : ''}`.toLowerCase();
}
/** Trop courants pour rapprocher deux noms qui ne sont pas identiques. */
const GENERIC = ['cafe', 'lecafe', 'coffee', 'thecoffee', 'coffeeshop'];
/** Les huit derniers chiffres : « +32 4 222 33 44 » et « 04 222 33 44 » sont le même numéro. */
const digits = (v: string | null | undefined) => { const d = (v ?? '').replace(/\D/g, ''); return d.length >= 8 ? d.slice(-8) : null; };

/** Fiches de la ville qui pourraient être le même lieu, fermées comprises, et pourquoi. Un simple voisin n'en est pas une. */
export function twins(list: Cafe[], c: { name: string; address: string; phone?: string | null; links: (string | null | undefined)[] }) {
  const name = normalizeName(c.name), street = streetKey(c.address), phone = digits(c.phone), mine = new Set(c.links.map(account).filter(Boolean));
  return list.flatMap((o) => {
    const other = normalizeName(o.name), short = other.length < name.length ? other : name, why = [
      ...(name && other && (other === name || (short.length >= 4 && !GENERIC.includes(short) && (other.includes(name) || name.includes(other)))) ? ['nom proche'] : []),
      ...(street && streetKey(o.address) === street ? ['même adresse'] : []),
      ...(phone && digits(o.phone) === phone ? ['même téléphone'] : []),
      ...([o.website, o.instagram, o.facebook].some((l) => mine.has(account(l))) ? ['même site ou compte'] : []),
    ];
    return why.length ? [`${o.slug} (${why.join(', ')})`] : [];
  });
}

const CONTACT = ['site', 'instagram', 'facebook', 'telephone', 'texte'] as const;
export const creer: Operation = {
  name: 'cafe creer', usage: 'cafe creer --ville <slug> --nom "…" --adresse "…" --cp <code> --lat <n> --lon <n> --source "…" [--quartier "…"] [--site …] [--instagram …] [--facebook …] [--telephone …] [--texte "…"] [--slug <slug>] [--distinct oui]   (brouillon invisible)',
  options: ['ville', 'nom', 'adresse', 'cp', 'lat', 'lon', 'source', 'quartier', ...CONTACT, 'slug', 'distinct'], sensitive: false,
  async plan(db, args, now) {
    const city = await db.select().from(cities).where(eq(cities.slug, need(args.ville, 'ville'))).get();
    if (!city) throw new OpsError(`Ville inconnue : ${args.ville}`);
    const name = need(args.nom, 'nom'), url = source(args.source), { address, postal, lat, lon } = await place(db, city.id, args), distinct = yes(args.distinct, 'distinct');
    if (name.length > 80) throw new OpsError('--nom : 80 caractères au plus.');
    const slug = args.slug?.trim() || fold(ligatures(name)).replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug)) throw new OpsError(`Slug invalide : « ${slug} ». Donne --slug.`);
    if (args.quartier !== undefined) await known(db, city.id, args.quartier);
    const contact = Object.fromEntries(CONTACT.flatMap((k) => {
      const v = args[k]?.trim();
      if (v && !FIELDS[k].ok(v)) throw new OpsError(`« ${k} » attend ${FIELDS[k].why}.`);
      return v ? [[k, v]] : [];
    })) as Partial<Record<(typeof CONTACT)[number], string>>;
    // Un café se cherche partout par son slug : il reste unique dans tout le guide.
    const taken = await db.select({ name: cafes.name, status: cafes.status }).from(cafes).where(or(eq(cafes.id, slug), eq(cafes.slug, slug))).get();
    if (taken) throw new OpsError(`Le slug « ${slug} » est déjà pris par « ${taken.name} » (${taken.status}). Même lieu : reprends cette fiche. Autre adresse : donne --slug.`);
    const list = await db.select().from(cafes).where(and(eq(cafes.cityId, city.id)));
    const same = twins(list, { name, address, phone: contact.telephone, links: [contact.site, contact.instagram, contact.facebook] }), near = list.filter((o) => haversineMeters(o, { lat, lon }) < 50).map((o) => o.slug);
    if (same.length && !distinct) throw new OpsError(`Doublon possible : ${same.join(' ; ')}. Vérifie, puis ajoute --distinct oui si c’est bien un autre café.`);
    // Le slug ne change jamais et n'existe qu'une fois : relancer retrouve la même fiche.
    const id = `${city.id}-${slug}`, at = today(now), missing = [...(args.quartier === undefined ? ['quartier'] : []), ...CONTACT.filter((k) => !contact[k])];
    const patches: Patch[] = [
      { table: 'cafes', key: { id }, before: null, after: {
        city_id: city.id, slug, name, address, postal_code: postal, quartier: args.quartier?.trim() ?? null, lat, lon, coords_source: url, website: contact.site ?? null, instagram: contact.instagram ?? null, facebook: contact.facebook ?? null,
        phone: contact.telephone ?? null, editorial_fr: contact.texte ?? null, status: 'draft', created_at: at, updated_at: at,
      } },
      { table: 'field_sources', key: { cafe_id: id, field: 'adresse', source_url: url }, before: null, after: { source_type: SOURCE_TYPE, verified_at: at } },
    ];
    return {
      action: 'cafe.create', entity: 'cafe', entityId: id, title: `${name} : nouveau brouillon à ${city.nameFr}`, held: false, payload: { slug },
      patches,
      effects: ['Brouillon invisible : ni page, ni progression. La publication se demande avec « cafe statut ».', mapLink(lat, lon)],
      warnings: [...(same.length ? [`Doublon possible, déclaré distinct : ${same.join(' ; ')}.`] : []), ...(near.length ? [`À moins de 50 m : ${near.join(', ')}.`] : []), ...(missing.length ? [`Sans : ${missing.join(', ')}.`] : [])],
      sensitive: same.length > 0,
    };
  },
};
