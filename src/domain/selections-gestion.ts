// La Gestion des sélections : ce que montrent ses écrans, et l'envoi de son formulaire. Les écritures sont dans selections.ts.
import { and, desc, eq, inArray, lt } from 'drizzle-orm';
import type { Db } from '../db/client';
import { auditLog, cafes as cafesTable, cities, selections } from '../db/schema';
import { champDe, lireContenu, lireDates, periode, resoudre, enFormulaire, type Dates, type Faute } from '../lib/gestion-selections';
import { plus, local } from '../lib/open-status';
import { EPINGLES_MAX, editee, LIBRE_MAX, REFUS, refus, themeOf, THEMES, type Edition } from '../lib/selections';
import { magazine } from '../lib/une';
import { accueilPublic, lireEdition, type AccueilCafe, type Ville } from './accueil';
import { MIN_ENVIE } from './cafes';
import { conflitAvec, controler, corrigerSelection, creerSelection, etat, historique, lireSelection, listeSelections, occupes, publierSelection, SelectionError, type Saisie, type SelectionRow } from './selections';

const contenuDe = (r: SelectionRow): Saisie => ({ theme: r.theme, title: r.title, intro: r.intro, pinned: r.pinned, excluded: r.excluded, featured: r.featured });
const pareil = (a: Saisie, b: Saisie) => JSON.stringify([a.theme, a.title, a.intro, a.pinned, a.excluded, a.featured]) === JSON.stringify([b.theme, b.title, b.intro, b.pinned, b.excluded, b.featured]);
const TROP_COURT = 'Il faut deux adresses avec photo, de deux maisons différentes. En dessous, l’Accueil garde son choix automatique.';

/** Une ville : ce que son Accueil montre maintenant, et toutes ses sélections par état. */
export async function ecranVille(db: Db, ville: Ville, now: Date) {
  const [e, rows] = await Promise.all([lireEdition(db, ville, now), listeSelections(db, ville.id)]);
  const by = (...s: string[]) => rows.map((x) => x.row).filter((r) => s.includes(etat(r, now)));
  const prevues = by('planned').sort((a, b) => +a.startsAt! - +b.startsAt!);
  return { selection: accueilPublic(e).selection, enCours: by('live')[0] ?? null, prevues, brouillons: by('draft'), finies: by('over', 'withdrawn') };
}

const JOURS_MAX = 31;
/** Les jours du créneau où la une prend une des adresses et n'en laisse pas deux : ces jours-là, l'Accueil montre son choix automatique.
 *  `toujours` : elle ne s'afficherait aucun jour. */
function joursSans(e: Edition, cafes: AccueilCafe[], from: Date, to: Date | null) {
  const jours: string[] = [], last = to && local(new Date(+to - 1)).day;
  let vus = 0;
  for (let day = local(from).day; vus < JOURS_MAX && (!last || day <= last); day = plus(day, 1), vus++) {
    const [une] = magazine(cafes, day);
    if (une && !editee(e, cafes, day, new Set([une.id])) && editee(e, cafes, day)) jours.push(day);
  }
  return { jours, toujours: vus > 0 && jours.length === vus };
}

/** Tout l'écran d'édition. `q` : ce qui est tapé et pas encore enregistré ; rien n'est écrit. */
export async function ecranSelection(db: Db, ville: Ville, r: SelectionRow | null, q: URLSearchParams, now: Date) {
  const form = enFormulaire(q), tz = ville.timezone, vue = r ? etat(r, now) : 'draft', fini = vue === 'over' || vue === 'withdrawn', depuis = vue === 'live' ? r!.startsAt : null;
  if (form.has('etait') && form.get('etait') !== ville.slug) for (const k of ['epingle', 'ecarte']) form.delete(k); // autre ville : ses adresses ne suivent pas
  const dates: Dates = !fini && (form.has('quand') || form.has('creneau') || form.has('fin-heure')) ? lireDates(form, ville, now, depuis)
    : resoudre({ quand: depuis ? 'garder' : 'date', debut: champDe(r?.startsAt ?? null, tz), fin: champDe(r?.endsAt ?? null, tz) }, ville, now, depuis);
  // Terminée ou retirée : l'aperçu montre son créneau d'alors.
  const span = fini && r!.startsAt ? { startsAt: r!.startsAt, endsAt: r!.endsAt } : dates.span, start = span?.startsAt ?? now;
  /** Sans elle : à ces instants, son ancien créneau ne compte plus. */
  const lire = async (at: Date) => { const e = await lireEdition(db, ville, at); if (r && e.edition?.id === r.id) e.edition = null; return e; };

  const base = await lireEdition(db, ville, start);
  const admis = (slug: string | null) => base.cafes.filter((c) => !refus(themeOf(slug), c, base.day));
  const themes = THEMES.map((t) => ({ ...t, n: admis(t.slug).length }));
  const tape = !fini && form.has('titre');
  const s: Saisie = tape ? lireContenu(form) : r ? contenuDe(r) : { theme: themes.find((t) => t.n >= MIN_ENVIE)?.slug ?? null, title: '', intro: null, pinned: [], excluded: [], featured: false };
  if (!s.title) s.title = themeOf(s.theme)?.title ?? '';
  const mine: Edition = { id: r?.id ?? 'apercu', ...s, startsAt: start, endsAt: span?.endsAt ?? null };

  const [avant, apres, busy, log] = await Promise.all([
    lire(dates.quand === 'maintenant' || !span ? now : new Date(+start - 1)), span?.endsAt ? lire(span.endsAt) : null, occupes(db, ville.id, r?.id ?? null), r ? historique(db, r.id) : [],
  ]);
  const pendant = accueilPublic({ ...base, edition: mine }).selection, tient = !!editee(mine, base.cafes, base.day);

  const perdues = [...s.pinned, ...s.excluded].filter((id) => !base.cafes.some((c) => c.id === id)).slice(0, 80);
  const noms = new Map([...base.cafes, ...(perdues.length ? await db.select({ id: cafesTable.id, name: cafesTable.name }).from(cafesTable).where(inArray(cafesTable.id, perdues)) : [])].map((c) => [c.id, c.name]));
  const ligne = (id: string) => { const no = refus(themeOf(s.theme), base.cafes.find((c) => c.id === id), base.day); return { id, name: noms.get(id) ?? 'Adresse inconnue', refus: no && REFUS[no] }; };
  const pris = new Set([...s.pinned, ...s.excluded]), souci = (() => { try { controler(s, base.cafes, base.day); return tient ? null : TROP_COURT; } catch (e) { if (e instanceof SelectionError) return e.message; throw e; } })();
  return {
    vue, fini, tz, themes, saisie: s, titreTape: tape ? String(form.get('titre')) : r?.title ?? '', dates, span, modifie: tape && !(r && pareil(s, contenuDe(r))),
    epinglees: s.pinned.map(ligne), ecartees: s.excluded.map(ligne), max: s.theme ? EPINGLES_MAX : LIBRE_MAX,
    libres: admis(s.theme).filter((c) => !pris.has(c.id)).map((c) => ({ id: c.id, name: c.name, quartier: c.quartier })).sort((a, b) => a.name.localeCompare(b.name, 'fr')),
    souci, conflit: !fini && dates.span ? conflitAvec(dates.span, busy, !!depuis) : null, historique: log,
    apercu: { avant: accueilPublic(avant).selection, pendant, apres: apres && accueilPublic(apres).selection, tient, sans: tient ? joursSans(mine, base.cafes, start, span?.endsAt ?? null) : null },
  };
}
export type EcranSelection = Awaited<ReturnType<typeof ecranSelection>>;

/** Un envoi refusé dit où il en est : `id` et `garde`, si le contenu est déjà enregistré. */
export type Envoi = { ok: true; id: string; text: string } | { ok: false; text: string; id?: string; garde?: boolean; conflit?: SelectionError['conflit']; fautes?: Faute[] };

/** Enregistre le contenu et, avec `publier`, le met à l'affiche ou le programme. Une date refusée n'écrit rien ; un créneau pris garde le contenu et ne touche à aucune date. */
export async function envoyer(db: Db, actor: string, ville: Ville, r: SelectionRow | null, form: FormData, publier: boolean, now: Date): Promise<Envoi> {
  const live = r && etat(r, now) === 'live';
  if (r && Number(form.get('lu')) !== +r.updatedAt) return { ok: false, id: r.id, text: 'Cette sélection a changé pendant que tu écrivais. Ta saisie est encore là : l’enregistrer remplacera l’autre version.' };
  const dates = publier ? lireDates(form, ville, now, live ? r.startsAt : null) : null;
  if (dates?.fautes.length) return { ok: false, id: r?.id, text: dates.fautes[0].text, fautes: dates.fautes };
  const span = dates?.span ?? null;
  let id = r?.id, garde = false;
  try {
    const { cafes, day } = await lireEdition(db, ville, span && span.startsAt > now ? span.startsAt : now);
    const s = controler(form.has('titre') || !r ? lireContenu(form) : contenuDe(r), cafes, day);
    if ((publier || live) && !editee({ id: '', ...s, startsAt: null, endsAt: null }, cafes, day)) throw new SelectionError(TROP_COURT);
    if (!r) id = await creerSelection(db, actor, ville.id, s, now);
    else if (!pareil(s, contenuDe(r))) await corrigerSelection(db, actor, r, s, +r.updatedAt, now);
    garde = true;
    if (!span) return { ok: true, id: id!, text: live ? 'Enregistré, et déjà sur l’Accueil.' : 'Enregistré.' };
    const row = (await lireSelection(db, id!))!.row;
    // Une milliseconde après l'enregistrement : le journal garde l'ordre des gestes, et l'Historique ne coupe pas une page entre les deux.
    if (row.status !== 'published' || +row.startsAt! !== +span.startsAt || +(row.endsAt ?? 0) !== +(span.endsAt ?? 0)) await publierSelection(db, actor, row, span, ville.timezone, new Date(+now + 1));
    const sans = joursSans({ id: '', ...s, ...span }, cafes, span.startsAt > now ? span.startsAt : now, span.endsAt);
    const mais = !sans.jours.length ? '' : ` Attention : ${sans.toujours ? 'elle ne s’affichera pas' : 'certains jours, elle ne s’affichera pas'}, la une montre déjà une de ses adresses.`;
    return { ok: true, id: id!, text: span.startsAt > now ? `Programmée à ${ville.name}, ${periode(span, ville.timezone)}.${mais}` : `À l’affiche à ${ville.name}, ${periode(span, ville.timezone)}.${mais}` };
  } catch (e) {
    if (!(e instanceof SelectionError)) throw e;
    return { ok: false, id, garde, conflit: e.conflit, text: garde ? `${r ? 'Le contenu est enregistré, les dates n’ont pas changé' : 'Le brouillon est enregistré, mais pas publié'}. ${e.message}` : e.message };
  }
}

/** Les gestes sur les sélections, pour l'Historique de la Gestion. */
export const gestesSelections = (db: Db, f: { before?: Date; limit: number }) =>
  db.select({ at: auditLog.createdAt, action: auditLog.action, actor: auditLog.actorId, before: auditLog.before, id: selections.id, title: selections.title, city: cities.nameFr })
    .from(auditLog).innerJoin(selections, eq(selections.id, auditLog.entityId)).innerJoin(cities, eq(cities.id, selections.cityId))
    .where(and(eq(auditLog.entity, 'selection'), f.before ? lt(auditLog.createdAt, f.before) : undefined)).orderBy(desc(auditLog.createdAt)).limit(f.limit);
