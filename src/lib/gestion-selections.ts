// Écran d'une sélection dans la Gestion : ses mots, et son formulaire, lu pareil depuis un envoi (POST) ou depuis l'adresse (aperçu, retour après un refus).
import type { Etat, Saisie } from '../domain/selections';
import { enClair, heureLocale, instantDe } from './heure-ville';
import { longDate } from './open-status';
import { readDay, toTime } from './saisie';
import { devant, themeOf } from './selections';

export const ETAT: Record<Etat, string> = { draft: 'Brouillon', planned: 'Programmée', live: 'À l’affiche', over: 'Terminée', withdrawn: 'Retirée' };
const ACTION: Record<string, string> = { 'selection.created': 'Brouillon créé', 'selection.edited': 'Corrigée', 'selection.planned': 'Programmée', 'selection.published': 'Mise à l’affiche', 'selection.withdrawn': 'Retirée' };
/** `before` : retirée avant son début, c'était une programmation. */
export const actionSelection = (x: { action: string; at: Date; before?: unknown }) =>
  (x.action === 'selection.withdrawn' && Date.parse((x.before as { startsAt?: string } | null)?.startsAt ?? '') > +x.at ? 'Programmation annulée' : ACTION[x.action] ?? x.action);
/** « du vendredi 2 janvier à 08:00 au lundi 5 janvier à 18:00 » */
export const periode = (s: { startsAt: Date; endsAt: Date | null }, tz: string) => (s.endsAt ? `du ${enClair(s.startsAt, tz)} au ${enClair(s.endsAt, tz)}` : `dès le ${enClair(s.startsAt, tz)}, sans date de fin`);
/** « Heure de Liège (Europe/Brussels) » */
export const fuseau = (v: { name: string; timezone: string }) => `Heure de ${v.name} (${v.timezone})`;

// ── Aperçu ──
/** Les trois lecteurs de l'aperçu, et le rappel qu'ils ont sous la une. Des exemples : jamais le passeport d'un vrai membre. */
export const LECTEURS = [
  { id: 'invite', label: 'Invité', qui: 'un invité', rappel: 'premier', nom: 'le rappel du premier tampon' },
  { id: 'membre', label: 'Membre', qui: 'un membre', rappel: 'objectif', nom: 'le rappel de son objectif' },
  { id: 'bon', label: 'Membre avec un bon', qui: 'un membre avec un bon', rappel: 'bon', nom: 'son bon qui finit' },
] as const;
export type Lecteur = (typeof LECTEURS)[number];
/** « Pour un invité : juste sous la une, avant le rappel du premier tampon. » Affichée sous l'aperçu et dite aux lecteurs d'écran. */
export const place = (s: { featured: boolean }, l: Lecteur) =>
  `Pour ${l.qui} : ${devant(s, l.rappel) ? `juste sous la une, avant ${l.nom}` : `sous ${l.nom}${s.featured ? ', le seul à passer devant' : ''}`}.`;

// ── Contenu ──
export const LIBRE = 'libre';
/** Les champs renvoyés dans l'adresse quand un envoi est refusé : rien de ce qui est tapé ne se perd. */
const CONTENU = ['theme', 'titre', 'intro', 'epingle', 'ecarte', 'avant'], DATES = ['quand', ...['debut', 'fin'].flatMap((c) => ['j', 'm', 'a', 'heure', 'fois'].map((k) => `${c}-${k}`))];
export function enAdresse(form: FormData, contenu: boolean) {
  const q = new URLSearchParams();
  for (const [k, v] of form) if (typeof v === 'string' && ((contenu && CONTENU.includes(k)) || DATES.includes(k))) q.append(k, v.slice(0, 600));
  return q;
}
export const enFormulaire = (q: URLSearchParams) => { const f = new FormData(); q.forEach((v, k) => f.append(k, v)); return f; };

/** Le contenu tapé, avec les gestes des petits boutons (monter, descendre, ôter) déjà faits. Titre vide : celui du thème. */
export function lireContenu(form: FormData): Saisie {
  const get = (k: string) => String(form.get(k) ?? ''), all = (k: string) => form.getAll(k).map(String).filter(Boolean).slice(0, 100);
  const slug = get('theme'), theme = slug === LIBRE || !slug ? null : slug;
  let pinned = all('epingle').filter((id) => id !== get('oter'));
  for (const [k, step] of [['monter', -1], ['descendre', 1]] as const) {
    const i = pinned.indexOf(get(k)), j = i + step;
    if (i >= 0 && j >= 0 && j < pinned.length) pinned = pinned.with(i, pinned[j]).with(j, pinned[i]);
  }
  return {
    theme, title: get('titre').slice(0, 200).trim() || (themeOf(theme)?.title ?? ''), intro: get('intro').slice(0, 600) || null, pinned,
    excluded: theme ? all('ecarte').filter((id) => id !== get('remettre')) : [], featured: form.has('avant'), // un dossier libre n'a que ses adresses : rien à écarter
  };
}

// ── Dates ──
export type Quand = 'maintenant' | 'date' | 'garder';
export interface Champ { jour: string; heure: string; /** Heure vécue deux fois : la première ou la seconde. */ fois: string }
export interface Faute { champ: 'debut' | 'fin'; kind: 'vide' | 'illisible' | 'absente' | 'double' | 'passee' | 'ordre'; text: string; first?: Date; second?: Date }
/** À dire pendant la saisie : une date encore à moitié remplie n'est pas une faute. */
export const fautesVues = (d: Dates) => d.fautes.filter((f) => f.kind !== 'vide' && (f.kind !== 'illisible' || (/^\d{4}-\d\d-\d\d$/.test(d[f.champ].jour) && /^\d\d:\d\d$/.test(d[f.champ].heure))));
export interface Dates { quand: Quand; debut: Champ; fin: Champ; span: { startsAt: Date; endsAt: Date | null } | null; fautes: Faute[] }
const VIDE: Champ = { jour: '', heure: '', fois: '' };

export function champDe(at: Date | null, tz: string): Champ {
  if (!at) return VIDE;
  const text = heureLocale(at, tz), i = instantDe(text, tz);
  return { jour: text.slice(0, 10), heure: text.slice(11), fois: i.kind === 'double' ? (+at === +i.second ? '2' : '1') : '' };
}
function instant(champ: Faute['champ'], c: Champ, v: { name: string; timezone: string }): Date | Faute | null {
  const le = champ === 'debut' ? 'Le début' : 'La fin';
  if (!c.jour && !c.heure) return null;
  const i = instantDe(`${c.jour}T${c.heure}`, v.timezone);
  if (i.kind === 'ok') return i.at;
  if (i.kind === 'double') {
    if (c.fois) return c.fois === '2' ? i.second : i.first;
    return { champ, kind: 'double', first: i.first, second: i.second, text: `${le} : ${c.heure} arrive deux fois à ${v.name} le ${longDate(c.jour)}, au passage à l’heure d’hiver. Choisis laquelle.` };
  }
  return i.kind === 'absente' ? { champ, kind: 'absente', text: `${le} : ${c.heure} n’existe pas à ${v.name} le ${longDate(c.jour)}. L’heure d’été fait sauter une heure. Choisis une autre heure.` }
    : { champ, kind: 'illisible', text: `${le} n’est pas une date complète. Vérifie le jour et l’heure.` };
}

/** Les dates tapées, à l'heure de la ville. `depuis` : la sélection est déjà à l'affiche, son début ne bouge plus. */
export function lireDates(form: FormData, v: { name: string; timezone: string }, now: Date, depuis: Date | null): Dates {
  const lu = (c: string): Champ => ({ jour: readDay(form, c), heure: toTime(String(form.get(`${c}-heure`) ?? '')), fois: /^[12]$/.exec(String(form.get(`${c}-fois`)))?.[0] ?? '' });
  const repris = /^(\d{1,14})-(\d{0,14})$/.exec(String(form.get('creneau') ?? '')); // le créneau libre proposé, repris d'un geste
  return resoudre({
    quand: depuis ? 'garder' : !repris && form.get('quand') === 'maintenant' ? 'maintenant' : 'date',
    debut: repris ? champDe(new Date(+repris[1]), v.timezone) : lu('debut'), fin: repris ? champDe(repris[2] ? new Date(+repris[2]) : null, v.timezone) : lu('fin'),
  }, v, now, depuis);
}
export function resoudre({ quand, ...c }: Pick<Dates, 'quand' | 'debut' | 'fin'>, v: { name: string; timezone: string }, now: Date, depuis: Date | null): Dates {
  const net = (x: Champ): Champ => ({ ...x, fois: instantDe(`${x.jour}T${x.heure}`, v.timezone).kind === 'double' ? x.fois : '' }), d = { quand, debut: net(c.debut), fin: net(c.fin) };
  const a = d.quand === 'garder' ? depuis : d.quand === 'maintenant' ? now : instant('debut', d.debut, v) ?? { champ: 'debut' as const, kind: 'vide' as const, text: 'Choisis le jour et l’heure du début.' };
  const b = instant('fin', d.fin, v), fautes = [a, b].filter((x): x is Faute => !!x && !(x instanceof Date));
  // À la minute près : « 9 h » reste possible pendant toute la minute.
  if (d.quand === 'date' && a instanceof Date && +a < +now - 60_000) fautes.push({ champ: 'debut', kind: 'passee', text: 'Le début est déjà passé. Choisis « Publier maintenant » ou une autre date.' });
  if (b instanceof Date && b <= now) fautes.push({ champ: 'fin', kind: 'passee', text: 'La fin est déjà passée.' });
  else if (a instanceof Date && b instanceof Date && b <= a) fautes.push({ champ: 'fin', kind: 'ordre', text: 'La fin doit venir après le début.' });
  return { ...d, span: a instanceof Date && !fautes.length ? { startsAt: a, endsAt: b as Date | null } : null, fautes };
}
