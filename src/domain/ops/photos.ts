// Photos d'une fiche : ajouter, ranger, cadrer, créditer, masquer, rétablir, effacer. Les fichiers sont préparés et envoyés par le Mac
// (scripts/photos/) avant l'écriture ; ici, seulement la base, qui décide de ce qui est visible. Mode d'emploi : docs/gestion.md.
import { and, asc, eq } from 'drizzle-orm';
import type { Db } from '../../db/client';
import { cafeMedia, cafes } from '../../db/schema';
import { OpsError, resolveCafe } from '../cafe-ops';
import { context, need } from './cafes';
import { canReturn, type Operation, type Patch, type Row } from './engine';

/** Origine des droits, et ce que la fiche affiche à côté du crédit. */
const RIGHTS: Record<string, (source: string) => string> = {
  quentin: () => "Where's Coffee?",
  cafe: () => 'transmise par le café',
  publiee: (source) => { const h = new URL(source).hostname; return h.endsWith('instagram.com') ? 'Instagram' : h.endsWith('facebook.com') ? 'Facebook' : 'site officiel'; },
};
const RIGHTS_USAGE = Object.keys(RIGHTS).join('|');
type Media = typeof cafeMedia.$inferSelect;

const url = (v: string) => { if (!URL.canParse(v) || !v.startsWith('https://')) throw new OpsError('--source attend une adresse qui commence par https://'); return v; };
function words(v: string, name: string, max: number) { const t = v.trim(); if (!t || t.length > max || t.includes('—')) throw new OpsError(`--${name} : 1 à ${max} caractères, sans tiret cadratin.`); return t; }
function rights(args: { droits?: string }) {
  if (args.droits === 'membre') throw new OpsError('Une photo de membre passe par sa proposition (contributions), pas par ici.');
  if (!args.droits || !Object.hasOwn(RIGHTS, args.droits)) throw new OpsError(`--droits est requis : ${RIGHTS_USAGE}. Origine inconnue : pas de publication.`);
  return args.droits;
}
const photosOf = (db: Db, cafeId: string) => db.select().from(cafeMedia).where(and(eq(cafeMedia.cafeId, cafeId), eq(cafeMedia.status, 'active'))).orderBy(asc(cafeMedia.position), asc(cafeMedia.id));
async function photo(db: Db, ref: string | undefined) {
  const m = await db.select().from(cafeMedia).where(eq(cafeMedia.id, need(ref, 'photo'))).get();
  if (!m) throw new OpsError(`Photo introuvable : ${ref}`);
  return { m, cafe: (await db.select().from(cafes).where(eq(cafes.id, m.cafeId)).get())! };
}
const set = (m: Pick<Media, 'id'>, before: Row, after: Row): Patch => ({ table: 'cafe_media', key: { id: m.id }, before, after });
const kept = 'Les fichiers restent : elle peut revenir. Le cache peut encore la montrer jusqu’à 24 h.';

const ajouter: Operation = {
  name: 'photo ajouter', usage: `photo ajouter --cafe <slug> --fichier <chemin> --credit "…" --droits ${RIGHTS_USAGE} [--source <url>] [--description "…"] [--couverture oui]`,
  options: ['cafe', 'fichier', 'credit', 'droits', 'source', 'description', 'couverture', 'empreinte'], sensitive: false,
  async plan(db, args, now) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), droits = rights(args), credit = words(need(args.credit, 'credit'), 'credit', 120);
    const source = url(args.source ?? (droits === 'quentin' ? 'https://wheres.coffee/' : need(undefined, 'source')));
    const alt = words(args.description ?? `${cafe.name}, photo du café`, 'description', 200);
    if (args.couverture !== undefined && args.couverture !== 'oui') throw new OpsError('--couverture attend « oui ».');
    if (!/^[0-9a-f]{64}$/.test(args.empreinte ?? '')) throw new OpsError('Fichier non préparé : passe par scripts/wc.ts.');
    // Nommée d'après son contenu : relancer retrouve la même photo au lieu d'en ajouter une seconde.
    const short = args.empreinte!.slice(0, 24), id = `${cafe.id}-${short}`, there = await db.select().from(cafeMedia).where(eq(cafeMedia.id, id)).get();
    if (there && there.status !== 'active') throw new OpsError(there.erased ? 'Cette photo a été effacée pour de bon de cette fiche.' : `Cette photo est déjà là, masquée : photo retablir --photo ${id}`);
    // Photos masquées comprises : rétablie, l'une d'elles ne doit pas prendre la place de celle-ci.
    const places = (await db.select({ p: cafeMedia.position }).from(cafeMedia).where(eq(cafeMedia.cafeId, cafe.id))).map((m) => m.p), first = args.couverture === 'oui';
    const position = !places.length ? 0 : first ? Math.min(...places) - 1 : Math.max(...places) + 1;
    return {
      action: 'photo.add', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : ajouter une photo${first ? ' en couverture' : ''}`,
      // Au jour près : la simulation et l'exécution donnent la même ligne.
      patches: there ? [] : [{ table: 'cafe_media', key: { id }, before: null, after: {
        cafe_id: cafe.id, r2_key: `cafes/${cafe.id}/${short}.webp`, source_url: source, author: credit, platform: RIGHTS[droits](source), retrieved_at: Math.floor(+now / 86_400_000) * 86_400_000, alt_fr: alt, status: 'active', position, rights: droits, erased: 0, focal_x: null, focal_y: null,
      } }], ...await context(db, cafe),
    };
  },
};

const ordre: Operation = {
  name: 'photo ordre', usage: 'photo ordre --cafe <slug> --photos <id>,<id>,…   (toutes les photos en ligne, la couverture d’abord)', options: ['cafe', 'photos'], sensitive: false,
  async plan(db, args) {
    const cafe = await resolveCafe(db, need(args.cafe, 'cafe')), live = await photosOf(db, cafe.id), ids = need(args.photos, 'photos').split(',').map((s) => s.trim());
    if (new Set(ids).size !== ids.length || ids.length !== live.length || !live.every((m) => ids.includes(m.id))) throw new OpsError(`Donne les ${live.length} photos en ligne, une fois chacune : ${live.map((m) => m.id).join(',')}`);
    const now = live.map((m) => m.position), slots = new Set(now).size === now.length ? now : now.map((_, i) => i);
    return { action: 'photo.order', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : ordre des photos`, patches: ids.map((id, i) => { const m = live.find((x) => x.id === id)!; return set(m, { position: m.position }, { position: slots[i] }); }), ...await context(db, cafe) };
  },
};

const cadrer: Operation = {
  name: 'photo cadrer', usage: 'photo cadrer --photo <id> --x 0..1 --y 0..1   (le point à garder dans le cadre ; 0,0 = en haut à gauche)', options: ['photo', 'x', 'y'], sensitive: false,
  async plan(db, args) {
    const { m, cafe } = await photo(db, args.photo);
    // Au centième : c'est aussi la précision du nom de l'image de partage.
    const at = (v: string | undefined, name: string) => { const n = Number(need(v, name)); if (!(n >= 0 && n <= 1)) throw new OpsError(`--${name} va de 0 à 1.`); return Math.round(n * 100) / 100; };
    if (m.status !== 'active') throw new OpsError('Photo masquée : rétablis-la d’abord.');
    return { action: 'photo.focus', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : cadrage d’une photo`, patches: [set(m, { focal_x: m.focalX, focal_y: m.focalY }, { focal_x: at(args.x, 'x'), focal_y: at(args.y, 'y') })], ...await context(db, cafe) };
  },
};

const credit: Operation = {
  name: 'photo credit', usage: `photo credit --photo <id> [--credit "…"] [--source <url>] [--droits ${RIGHTS_USAGE}] [--description "…"]`, options: ['photo', 'credit', 'source', 'droits', 'description'], sensitive: false,
  async plan(db, args) {
    const { m, cafe } = await photo(db, args.photo);
    // Son nom ne doit pas entrer dans l'historique, qui survit à son compte.
    if (m.platform === 'membre') throw new OpsError('Photo d’un membre : son crédit suit sa proposition.');
    if (m.platform === 'owner' && args.credit !== undefined) throw new OpsError('Crédit écrit par le gérant : c’est à lui de le changer.');
    const source = args.source === undefined ? m.sourceUrl : url(args.source), droits = args.droits === undefined ? null : rights(args);
    const after: Row = {
      ...(args.credit === undefined ? {} : { author: words(args.credit, 'credit', 120) }), ...(args.source === undefined ? {} : { source_url: source }),
      ...(args.description === undefined ? {} : { alt_fr: words(args.description, 'description', 200) }), ...(droits ? { rights: droits, platform: RIGHTS[droits](source) } : {}),
    };
    if (!Object.keys(after).length) throw new OpsError('Rien à changer : --credit, --source, --droits ou --description.');
    const was: Row = { author: m.author, source_url: m.sourceUrl, alt_fr: m.altFr, rights: m.rights, platform: m.platform };
    return { action: 'photo.credit', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : crédit d’une photo`, patches: [set(m, Object.fromEntries(Object.keys(after).map((k) => [k, was[k]])), after)], ...await context(db, cafe) };
  },
};

const masquer: Operation = {
  name: 'photo masquer', usage: 'photo masquer --photo <id>', options: ['photo'], sensitive: false,
  async plan(db, args) {
    const { m, cafe } = await photo(db, args.photo), c = await context(db, cafe), live = await photosOf(db, cafe.id);
    const warnings = [...c.warnings, ...(m.status === 'active' && live.length === 1 ? ['C’est la dernière photo de la fiche.'] : [])];
    const effects = [kept, ...(m.id === live[0]?.id && live.length > 1 ? ['C’était la couverture : la suivante prend sa place.'] : [])];
    return { action: 'photo.hide', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : masquer une photo`, patches: [set(m, { status: m.status }, { status: 'removed' })], effects, ...c, warnings };
  },
};

const retablir: Operation = {
  name: 'photo retablir', usage: 'photo retablir --photo <id>', options: ['photo'], sensitive: false,
  async plan(db, args) {
    const { m, cafe } = await photo(db, args.photo);
    if (m.status !== 'active') await canReturn(db, m.id);
    return { action: 'photo.show', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : rétablir une photo`, patches: [set(m, { status: m.status }, { status: 'active' })], effects: ['Elle revient à sa place.'], ...await context(db, cafe) };
  },
};

const effacer: Operation = {
  name: 'photo effacer', usage: 'photo effacer --photo <id>', options: ['photo'], sensitive: true,
  async plan(db, args) {
    const { m, cafe } = await photo(db, args.photo), c = await context(db, cafe);
    return {
      action: 'photo.erase', entity: 'cafe', entityId: cafe.id, title: `${cafe.name} : effacer une photo pour de bon`, patches: [set(m, { status: m.status, erased: m.erased ? 1 : 0 }, { status: 'removed', erased: 1 })],
      effects: ['Irréversible : l’original, la version publique, ses tailles et ses images de partage partent. Aucune annulation possible. Le cache peut encore la montrer jusqu’à 24 h.'], ...c,
    };
  },
};

export const PHOTO_OPS: readonly Operation[] = [ajouter, ordre, cadrer, credit, masquer, retablir, effacer];
