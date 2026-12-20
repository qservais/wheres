// Affichage de la collection (passeport, planche, profil public) : noms et « prochain sticker ».
// Lecture seule des données déjà calculées par src/domain/badges.ts ; aucune règle de déblocage ici.
import type { BadgeInfo, Progress } from '../domain/badges';

/** Titre et petite ligne passés à BadgeStamp (nom de ville pour un palier, ville pour un quartier ou un thème). */
export const stampText = (i: BadgeInfo) => {
  const ville = i.family === 'ville';
  return { title: ville ? (i.city ?? i.name) : i.name, sub: ville ? i.name : i.family === 'voyage' ? '' : (i.city ?? '') };
};

/** Nom lisible hors contexte : « Liège · Bronze », « Outremeuse », « First Sip ». */
export const stickerName = (i: BadgeInfo) => (i.family === 'ville' && i.city ? `${i.city} · ${i.name}` : i.name);

/** Le sticker non obtenu le plus avancé (part faite, puis moins de cafés restants, puis nom). */
export function nextSticker(progress: Record<string, Progress>, info: Record<string, BadgeInfo>, held: Set<string>) {
  let best: { id: string; p: Progress } | undefined;
  const score = (p: Progress) => p.current / p.target;
  for (const id of Object.keys(info)) {
    const p = progress[id];
    if (held.has(id) || !p || p.target <= 0 || info[id].family === 'boutique') continue;
    if (
      !best ||
      score(p) > score(best.p) ||
      (score(p) === score(best.p) && (p.target - p.current < best.p.target - best.p.current ||
        (p.target - p.current === best.p.target - best.p.current && info[id].name.localeCompare(info[best.id].name, 'fr') < 0)))
    ) best = { id, p };
  }
  return best;
}
