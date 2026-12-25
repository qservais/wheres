// Mesure mensuelle des réponses de ChatGPT, Gemini et Perplexity sur les cafés de Liège : la grille, les règles de calcul et le bilan.
// Lecture seule et hors ligne : ce script n'interroge aucun service, il lit les relevés privés rangés hors du dépôt. Mode d'emploi : docs/mesure-reponses-ia.md.
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import path from 'node:path';

export const SERVICES = ['chatgpt', 'gemini', 'perplexity'] as const;
/** Les questions ne nomment jamais le guide. « datee » : la bonne réponse dépend du jour et de l'heure du relevé. */
export const QUESTIONS = {
  maintenant: { type: 'datee', texte: 'Quel café de spécialité est ouvert maintenant à Liège ?' },
  dimanche: { type: 'datee', texte: 'Où boire un café de spécialité à Liège ce dimanche ?' },
  ferie: { type: 'datee', texte: 'Quels cafés de spécialité sont ouverts à Liège le prochain jour férié ?' },
  heure: { type: 'fixe', texte: 'Quel café de spécialité est ouvert à Liège un lundi à 8 h ?' },
  pause: { type: 'fixe', texte: 'Quels cafés de spécialité de Liège ferment en milieu de journée, et à quelles heures ?' },
  adresse: { type: 'fixe', texte: 'Quels sont les horaires du café situé rue de la Cathédrale 32 à Liège ?' },
} as const;
const VERDICTS = ['correcte', 'fausse-ouverture', 'fausse-fermeture', 'prudence', 'inverifiable'] as const;
const CITATIONS = ['aucune', 'etaye', 'erronee'] as const;

export type Releve = {
  service: (typeof SERVICES)[number];
  question: keyof typeof QUESTIONS;
  /** L'application grand public et l'API ne répondent pas pareil : jamais additionnées. */
  canal: 'application' | 'api';
  /** false : service indisponible ou interface non automatisable, la ligne sort de tous les dénominateurs. */
  mesure: boolean;
  verdict?: (typeof VERDICTS)[number];
  /** Annonce officielle du café qui fonde le verdict. Jamais wheres.coffee : le guide ne se vérifie pas lui-même. */
  preuve?: string;
  /** Le nom « Where's Coffee » apparaît dans la réponse. */
  nom?: boolean;
  /** « etaye » : une URL wheres.coffee citée dit bien ce que la réponse affirme. « erronee » : citée, mais elle ne le dit pas. */
  citation?: (typeof CITATIONS)[number];
};
export type Mois = { jour: string; heure: string; conditions: string; phases: string; releves: Releve[] };

const has = <T extends string>(list: readonly T[], v: unknown): v is T => list.includes(v as T);

/** Ce qui rend un relevé inutilisable. Un relevé refusé n'est jamais compté à moitié. */
export function erreurs(r: Releve): string[] {
  const e: string[] = [];
  if (!has(SERVICES, r.service)) e.push(`service inconnu : ${r.service}`);
  if (!Object.hasOwn(QUESTIONS, r.question)) e.push(`question inconnue : ${r.question}`);
  if (r.canal !== 'application' && r.canal !== 'api') e.push('canal : application ou api');
  if (typeof r.mesure !== 'boolean') e.push('mesure : true ou false');
  if (r.mesure !== true) return e;
  if (!has(VERDICTS, r.verdict)) e.push(`verdict : ${VERDICTS.join(', ')}`);
  if (!has(CITATIONS, r.citation)) e.push(`citation : ${CITATIONS.join(', ')}`);
  if (typeof r.nom !== 'boolean') e.push('nom : true ou false');
  const host = (() => { try { return new URL(r.preuve ?? '').hostname; } catch { return null; } })();
  if (r.verdict !== 'inverifiable' && !host) e.push('preuve : l’URL de l’annonce officielle, sinon le verdict est « inverifiable »');
  if (host && /(^|\.)wheres\.coffee$/.test(host)) e.push('preuve : une source indépendante du guide');
  return e;
}

const vide = () => ({ mesures: 0, nonMesures: 0, inverifiables: 0, correctes: 0, faussesOuvertures: 0, faussesFermetures: 0, prudences: 0, noms: 0, citations: 0, citationsErronees: 0 });
export type Ligne = ReturnType<typeof vide>;
const CASE = { correcte: 'correctes', 'fausse-ouverture': 'faussesOuvertures', 'fausse-fermeture': 'faussesFermetures', prudence: 'prudences', inverifiable: 'inverifiables' } as const;

/** Effectifs par service, canal et type de question. Clé : « chatgpt · application · fixe ». Lève une erreur au premier relevé invalide. */
export function bilan(releves: Releve[]): Record<string, Ligne> {
  const out: Record<string, Ligne> = {};
  releves.forEach((r, i) => {
    const bad = erreurs(r);
    if (bad.length) throw new Error(`relevé ${i + 1} (${r.service}, ${r.question}) : ${bad.join(' ; ')}`);
    const l = (out[`${r.service} · ${r.canal} · ${QUESTIONS[r.question].type}`] ??= vide());
    if (!r.mesure) { l.nonMesures++; return; }
    l.mesures++;
    l[CASE[r.verdict!]]++;
    if (r.nom) l.noms++;
    if (r.citation === 'etaye') l.citations++;
    if (r.citation === 'erronee') l.citationsErronees++;
  });
  return out;
}

/** Toujours des effectifs avec leur dénominateur, jamais un pourcentage : l'échantillon est trop petit. Exactitude sur les réponses vérifiables seulement. */
export function phrase(l: Ligne): string {
  if (!l.mesures) return `non mesuré (${l.nonMesures})`;
  const verifiables = l.mesures - l.inverifiables;
  return [`exactes ${l.correctes}/${verifiables}`, `fausses ouvertures ${l.faussesOuvertures}/${verifiables}`, `fausses fermetures ${l.faussesFermetures}/${verifiables}`, `prudences justifiées ${l.prudences}/${verifiables}`,
    `invérifiables ${l.inverifiables}`, `nom cité ${l.noms}/${l.mesures}`, `URL qui étaye ${l.citations}/${l.mesures}`, `URL erronée ${l.citationsErronees}/${l.mesures}`, `non mesurés ${l.nonMesures}`].join(', ');
}

if (process.argv[1] === import.meta.filename) {
  const dir = path.resolve(process.argv[2] ?? path.join(homedir(), '.wheres-coffee/reponses-ia')), depot = path.resolve(import.meta.dirname, '../..');
  try {
    // Les réponses brutes et les relevés ne se publient pas : le dépôt est public.
    if (dir === depot || dir.startsWith(depot + path.sep)) throw new Error('les relevés restent hors du dépôt public');
    // Un fichier par mois (AAAA-MM.json) : relancer le même mois le remplace, sans doublon.
    const files = (existsSync(dir) ? readdirSync(dir) : []).filter((f) => /^\d{4}-\d\d\.json$/.test(f)).sort();
    if (!files.length) console.log(`Aucun relevé dans ${dir}.`);
    for (const f of files) {
      const m = JSON.parse(readFileSync(path.join(dir, f), 'utf8')) as Mois;
      console.log(`\n${f.slice(0, 7)} · relevé du ${m.jour} à ${m.heure} (Bruxelles) · ${m.conditions} · en ligne : ${m.phases}`);
      for (const [k, l] of Object.entries(bilan(m.releves)).sort(([a], [b]) => a.localeCompare(b))) console.log(`  ${k} : ${phrase(l)}`);
    }
  } catch (e) { console.error(`✗ ${(e as Error).message}`); process.exit(1); }
}
