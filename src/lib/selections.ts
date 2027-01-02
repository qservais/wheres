// Sélections de l'Accueil : un thème choisi tout seul chaque semaine, ou le dossier de la rédaction. Fonctions pures.
// Un café n'entre dans un thème que par une étiquette ou un horaire de sa fiche. Rien n'est déduit d'une photo.
import { inEnvie, MIN_ENVIE } from '../domain/cafes';
import { plus, slots, weekday, type Times } from './open-status';
import { melange, semaine } from './une';

export const TITRE_MAX = 36, INTRO_MAX = 180, EPINGLES_MAX = 2;
/** Dossier libre : deux adresses font une paire, trois une page. */
export const MIN_LIBRE = 2, LIBRE_MAX = 12;
const DIMANCHE = 6, MIDI = 12 * 60;

export interface SelCafe { id: string; name: string; quartier: string | null; status: string; tags: string[]; specialties?: string[] | null; photo: unknown; times: Times | null; /** Maison à plusieurs adresses : une seule dans l'aperçu. */ brand?: string | null }
export interface Theme { slug: string; tag?: string; title: string; /** Une ligne sous le titre quand la rédaction n'a rien écrit : vraie pour toutes les adresses du thème. */ mot: string; label: string; /** Page de thème de la ville (src/lib/themes.ts). */ path: string }

export const THEMES: Theme[] = [
  { slug: 'patisseries', tag: 'patisserie', title: 'La pause sucrée', mot: 'Un bon café, et de quoi l’accompagner.', label: 'Pâtisseries' },
  { slug: 'terrasse', tag: 'terrasse', title: 'Une table dehors', mot: 'Pour les jours où le café se boit au grand air.', label: 'Terrasses' },
  { slug: 'matcha', tag: 'matcha', title: 'Matcha en ville', mot: 'Pour les jours où le café peut attendre.', label: 'Matcha' },
  { slug: 'chiens-admis', tag: 'chiens', title: 'Avec ton chien', mot: 'Le café se boit à deux, laisse comprise.', label: 'Chiens admis' },
  { slug: 'specialite', tag: 'specialty', title: 'Café de spécialité', mot: 'Des grains choisis, travaillés avec soin.', label: 'Café de spécialité' },
  { slug: 'torrefacteurs', tag: 'torrefaction', title: 'Torréfié sur place', mot: 'L’odeur du grain chaud, avant même la première tasse.', label: 'Torréfacteurs' },
  { slug: 'brunch', tag: 'brunch', title: 'Le café, et le brunch', mot: 'Pour les matins qui se terminent après midi.', label: 'Brunch' },
  { slug: 'travailler', tag: 'teletravail', title: 'Ouvrir l’ordinateur', mot: 'De quoi avancer, une tasse à portée de main.', label: 'Où travailler' },
  { slug: 'ouvert-dimanche', title: 'Dimanche matin', mot: 'Déjà ouverts quand la ville dort encore.', label: 'Ouverts le dimanche matin' },
].map((t) => ({ ...t, path: `cafes/${t.slug}/` }));
/** Le grain de la sélection : la pose d'origine qui raconte son thème. L'app iPhone la reçoit dans `pose` (docs/api-mobile.md). */
const POSES: Record<string, string> = { terrasse: '05-coffee-break', matcha: '18-latte', 'chiens-admis': '02-explore', specialite: '16-approved', torrefacteurs: '29-grind', travailler: '15-review', 'ouvert-dimanche': '05-coffee-break' };
export const poseSelection = (theme: string | null) => POSES[theme ?? ''] ?? '20-cups';
export const themeOf = (slug: string | null) => THEMES.find((t) => t.slug === slug);

/** Ce dimanche-ci, avant midi, pour sûr : les jours particuliers et les fériés non confirmés écartent l'adresse. */
const dimanche = (c: SelCafe, day: string) => !!c.times && !!slots(c.times, plus(day, DIMANCHE - weekday(day)))?.some(([a]) => a < MIDI);
const fits = (t: Theme, c: SelCafe, day: string) => (t.tag ? inEnvie(t.slug, t.tag, c) : dimanche(c, day));

export type Refus = 'absente' | 'fermee' | 'theme';
export const REFUS: Record<Refus, string> = { absente: 'Cette adresse n’est plus dans le guide de la ville.', fermee: 'Cette adresse est fermée pour le moment.', theme: 'Sa fiche ne porte pas ce thème.' };
/** Pourquoi une adresse ne peut pas être dans ce dossier ; null si elle le peut. */
export function refus(theme: Theme | undefined, c: SelCafe | undefined, day: string): Refus | null {
  if (!c) return 'absente';
  if (c.status !== 'published') return 'fermee';
  return theme && !fits(theme, c, day) ? 'theme' : null;
}

export interface Edition { id: string; theme: string | null; title: string; intro: string | null; pinned: string[]; excluded: string[]; featured: boolean; startsAt: Date | null; endsAt: Date | null }
/** `page` : la page du dossier modifié ; `theme` : la page de thème, inchangée ; `paire` : deux liens directs, sans page. */
export interface Selection<T> { id: string | null; theme: string | null; title: string; intro: string | null; cafes: T[]; apercu: [T, T]; lien: 'page' | 'theme' | 'paire'; featured: boolean; until: Date | null; /** Nombre d'adresses au bout du lien. */ n: number }

/** Mélange de la semaine, puis une adresse à la fois en évitant de répéter une maison ou un quartier. */
function varier<T extends SelCafe>(list: T[], seed: string, after: T[] = []) {
  const left = list.map((c) => ({ c, h: melange(`${seed}|${c.id}`) })).sort((a, b) => a.h - b.h).map((x) => x.c), out = [...after];
  while (left.length) {
    const brand = (c: T) => !!c.brand && out.some((o) => o.brand === c.brand), near = (c: T) => !!c.quartier && out.at(-1)?.quartier === c.quartier;
    const i = [left.findIndex((c) => !brand(c) && !near(c)), left.findIndex((c) => !brand(c)), 0].find((n) => n >= 0)!;
    out.push(...left.splice(i, 1));
  }
  return out.slice(after.length);
}

/** Les adresses d'un dossier : les épinglées dans l'ordre voulu, puis le thème. Une épinglée devenue inadmissible laisse sa place au thème. */
export function adresses<T extends SelCafe>(e: Pick<Edition, 'theme' | 'pinned' | 'excluded'>, cafes: T[], day: string): T[] {
  const theme = themeOf(e.theme), out = new Set(e.excluded), by = new Map(cafes.map((c) => [c.id, c]));
  if (e.theme && !theme) return []; // thème retiré du code : pas de liste devinée
  const head = [...new Set(e.pinned)].flatMap((id) => { const c = by.get(id); return !out.has(id) && !refus(theme, c, day) ? [c!] : []; });
  if (!theme) return head;
  const rest = cafes.filter((c) => !out.has(c.id) && !head.includes(c) && !refus(theme, c, day));
  return [...head, ...varier(rest, `${theme.slug}|${semaine(day)}`, head)];
}

/** Deux adresses photographiées, de deux maisons, absentes du haut de la page. Dans l'ordre du dossier.
 *  `repete` : une adresse déjà montrée plus haut revient plutôt que de perdre le dossier. */
function apercu<T extends SelCafe>(list: T[], avoid: ReadonlySet<string>, repete = false): [T, T] | null {
  const photo = list.filter((c) => c.photo), free = photo.filter((c) => !avoid.has(c.id)), ok = repete ? [...free, ...photo.filter((c) => avoid.has(c.id))] : free, [a] = ok, b = ok.find((c) => c !== a && !(c.brand && c.brand === a.brand));
  return a && b ? (list.indexOf(a) < list.indexOf(b) ? [a, b] : [b, a]) : null;
}

/** Le dossier de la rédaction s'il tient encore, sinon null. Programmé, il s'affiche : dans une très petite ville, une de ses adresses peut aussi être plus haut. */
export function editee<T extends SelCafe>(e: Edition, cafes: T[], day: string, avoid: ReadonlySet<string> = new Set()): Selection<T> | null {
  const list = adresses(e, cafes, day), two = apercu(list, avoid, true);
  return two && { id: e.id, theme: e.theme, title: e.title, intro: e.intro ?? themeOf(e.theme)?.mot ?? null, cafes: list, apercu: two, lien: list.length >= MIN_ENVIE ? 'page' : 'paire', featured: e.featured, until: e.endsAt, n: list.length };
}

/** Le thème de la semaine. `pages` : les adresses de chaque page de thème qui existe, dans leur ordre ; le lien, le compte et l'aperçu les suivent.
 *  Le dimanche matin ne sort qu'à partir du jeudi. */
export function automatique<T extends SelCafe>(cafes: T[], day: string, pages: ReadonlyMap<string, string[]>, avoid: ReadonlySet<string> = new Set()): Selection<T> | null {
  const turn = semaine(day), by = new Map(cafes.map((c) => [c.id, c]));
  for (let i = 0; i < THEMES.length; i++) {
    const t = THEMES[(turn + i) % THEMES.length], page = pages.get(t.slug);
    if (!page || (!t.tag && weekday(day) < 3)) continue;
    const at = (c: T) => page.indexOf(c.id);
    const two = apercu(adresses({ theme: t.slug, pinned: [], excluded: [] }, cafes, day).filter((c) => at(c) >= 0), avoid);
    if (!two) continue;
    two.sort((a, b) => at(a) - at(b));
    return { id: null, theme: t.slug, title: t.tag || page.every((id) => by.has(id) && dimanche(by.get(id)!, day)) ? t.title : 'Ouvert ce dimanche', intro: t.mot, cafes: page.flatMap((id) => by.get(id) ?? []), apercu: two, lien: 'theme', featured: false, until: null, n: page.length };
  }
  return null;
}

/** Ces adresses-là ailleurs dans la page, le dossier garde-t-il deux adresses à lui ? La une s'en sert pour lui céder la place. */
export const libre = <T extends SelCafe>(e: Edition, cafes: T[], day: string, avoid: ReadonlySet<string>) => !!apercu(adresses(e, cafes, day), avoid);

export const selectionDuMoment = <T extends SelCafe>(e: Edition | null, cafes: T[], day: string, pages: ReadonlyMap<string, string[]>, avoid?: ReadonlySet<string>) =>
  (e && editee(e, cafes, day, avoid)) ?? automatique(cafes, day, pages, avoid);

/** Une sélection mise en avant passe devant le rappel du passeport, jamais devant un bon qui finit. */
export const devant = (s: { featured: boolean } | null, rappel?: string) => !!s?.featured && rappel !== 'bon';
export type Rubrique = 'une' | 'rappel' | 'selection' | 'quartiers';
/** L'ordre des rubriques de l'Accueil, tel que la page le compose et que l'aperçu de la Gestion le montre. */
export const ordre = (s: { featured: boolean } | null, rappel?: string): Rubrique[] => ['une', ...(devant(s, rappel) ? ['selection', 'rappel'] as const : ['rappel', 'selection'] as const), 'quartiers'];

type Span = { startsAt: Date; endsAt: Date | null };
/** Début inclus, fin exclue : deux créneaux qui se touchent ne se gênent pas. */
export const chevauche = (a: Span, b: Span) => +a.startsAt < +(b.endsAt ?? Infinity) && +b.startsAt < +(a.endsAt ?? Infinity);
/** Le même créneau, posé juste après celui qui gêne ; null si l'autre n'a pas de fin. */
export const decale = (a: Span, busy: Span): Span | null => (busy.endsAt ? { startsAt: busy.endsAt, endsAt: a.endsAt && new Date(+busy.endsAt + (+a.endsAt - +a.startsAt)) } : null);
