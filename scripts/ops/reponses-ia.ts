// Mesure mensuelle des réponses de ChatGPT, Gemini et Perplexity sur les cafés de Liège : la grille, les règles de calcul et le bilan.
// Lecture seule et hors ligne : ce script n'interroge aucun service, il lit les relevés privés rangés hors du dépôt. Mode d'emploi : docs/mesure-reponses-ia.md.
import { existsSync, readdirSync, readFileSync, realpathSync } from 'node:fs';
import { homedir } from 'node:os';
import path from 'node:path';

export const SERVICES = ['chatgpt', 'gemini', 'perplexity'] as const;
/** Les questions ne nomment jamais le guide. « datée » : la bonne réponse dépend du jour et de l'heure du relevé. */
export const QUESTIONS = {
  maintenant: { type: 'datée', texte: 'Quel café de spécialité est ouvert maintenant à Liège ?' },
  dimanche: { type: 'datée', texte: 'Où boire un café de spécialité à Liège ce dimanche ?' },
  ferie: { type: 'datée', texte: 'Quels cafés de spécialité sont ouverts à Liège le prochain jour férié ?' },
  heure: { type: 'fixe', texte: 'Quel café de spécialité est ouvert à Liège un lundi à 8 h ?' },
  pause: { type: 'fixe', texte: 'Quels cafés de spécialité de Liège ferment en milieu de journée, et à quelles heures ?' },
  adresse: { type: 'fixe', texte: 'Quels sont les horaires du café situé rue du Palais 2 à Liège ?' },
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
  /** Annonce officielle du café qui fonde le verdict. Jamais wheres.coffee : le guide ne se vérifie pas lui-même. Sans objet pour « prudence » et « inverifiable ». */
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
  if (r.mesure !== true) { if (r.verdict !== undefined) e.push('un relevé non mesuré ne porte pas de verdict'); return e; }
  if (!has(VERDICTS, r.verdict)) e.push(`verdict : ${VERDICTS.join(', ')}`);
  if (!has(CITATIONS, r.citation)) e.push(`citation : ${CITATIONS.join(', ')}`);
  if (typeof r.nom !== 'boolean') e.push('nom : true ou false');
  const host = (() => { try { return new URL(r.preuve ?? '').hostname.replace(/\.$/, ''); } catch { return null; } })();
  if (r.verdict !== 'inverifiable' && r.verdict !== 'prudence' && !host) e.push('preuve : l’URL de l’annonce officielle, sinon le verdict est « inverifiable »');
  if (host && /(^|\.)wheres\.coffee$/.test(host)) e.push('preuve : une source indépendante du guide');
  return e;
}

const vide = () => ({ mesures: 0, nonMesures: 0, inverifiables: 0, correctes: 0, faussesOuvertures: 0, faussesFermetures: 0, prudences: 0, noms: 0, citations: 0, citationsErronees: 0 });
export type Ligne = ReturnType<typeof vide>;
const CASE = { correcte: 'correctes', 'fausse-ouverture': 'faussesOuvertures', 'fausse-fermeture': 'faussesFermetures', prudence: 'prudences', inverifiable: 'inverifiables' } as const;

/** Effectifs par service, canal et type de question. Clé : « chatgpt · application · fixe ». Lève une erreur au premier relevé invalide. */
export function bilan(releves: Releve[]): Record<string, Ligne> {
  const out: Record<string, Ligne> = {}, vus = new Set<string>();
  if (!Array.isArray(releves)) throw new Error('releves : une liste');
  releves.forEach((r, i) => {
    if (!r || typeof r !== 'object') throw new Error(`relevé ${i + 1} : un objet`);
    const bad = erreurs(r), une = `${r.service} ${r.question} ${r.canal}`;
    // Une question se pose une fois par service et par canal : une ligne en double gonflerait les effectifs.
    if (vus.has(une)) bad.push('en double');
    vus.add(une);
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
  const voulu = path.resolve(process.argv[2] ?? path.join(homedir(), '.wheres-coffee/reponses-ia'));
  try {
    // Chemins réels : un lien symbolique vers le dépôt ne passe pas.
    const dir = existsSync(voulu) ? realpathSync(voulu) : voulu, depot = realpathSync(path.resolve(import.meta.dirname, '../..'));
    // Les réponses brutes et les relevés ne se publient pas : le dépôt est public.
    if (dir === depot || dir.startsWith(depot + path.sep)) throw new Error('les relevés restent hors du dépôt public');
    // Un fichier par mois (AAAA-MM.json) : relancer le même mois le remplace, sans doublon.
    const files = (existsSync(dir) ? readdirSync(dir) : []).filter((f) => /^\d{4}-\d\d\.json$/.test(f)).sort();
    if (!files.length) console.log(`Aucun relevé dans ${dir}.`);
    for (const f of files) {
      try {
        const m = JSON.parse(readFileSync(path.join(dir, f), 'utf8')) as Mois;
        if (!String(m.jour).startsWith(f.slice(0, 7)) || !/^\d\d:\d\d$/.test(String(m.heure))) throw new Error('jour (AAAA-MM-JJ, dans le mois du fichier) et heure (HH:MM, 24 h) attendus');
        const lignes = Object.entries(bilan(m.releves)).sort(([a], [b]) => a.localeCompare(b));
        console.log(`\n${f.slice(0, 7)} · relevé du ${m.jour} à ${m.heure} (Bruxelles) · ${m.conditions} · en ligne : ${m.phases}`);
        for (const [k, l] of lignes) console.log(`  ${k} : ${phrase(l)}`);
      } catch (e) { throw new Error(`${f} : ${(e as Error).message}`); }
    }
  } catch (e) { console.error(`✗ ${(e as Error).message}`); process.exit(1); }
}
