import { OpsError } from '../cafe-ops';

/** Un entier de 1 à `max`, écrit en chiffres. Rien d'autre : ni « 1e2 », ni « 5.5 », ni vide. */
export function wholeNumber(value: string | number, max: number, name: string): number {
  const n = /^\d{1,6}$/.test(String(value)) ? Number(value) : NaN;
  if (!(n >= 1 && n <= max)) throw new OpsError(`--${name} attend un nombre entier de 1 à ${max}.`);
  return n;
}

/** Pourquoi ce dossier ne peut pas écrire en production, ou null : seul le code relu et fusionné écrit. */
export function notReleased(git: { behind: number; ahead: number; modified: string[] }): string | null {
  if (git.modified.length) return `Ce dossier contient des modifications non enregistrées (${git.modified.slice(0, 3).join(', ')}${git.modified.length > 3 ? '…' : ''}).`;
  if (git.ahead) return `Ce dossier contient ${git.ahead} commit(s) absents de main : ce code n’a pas été fusionné.`;
  if (git.behind) return `Ce dossier a ${git.behind} commit(s) de retard sur main.`;
  return null;
}

/** Au-delà, des horaires sont à revérifier (décision du 24/12/2026). */
export const HOURS_OLD_DAYS = 90;
