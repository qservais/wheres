/** Scan des QR de comptoir : prêt, mis de côté le 24/12/2026. `true` rallume les boutons, la caméra et leurs tests. Un QR déjà imprimé ouvre toujours sa fiche. */
export const SCANNER: boolean = false;
/** Guide de première ouverture de l'app. `false` l'éteint partout ; l'étape, les autorisations et les alertes de chacun restent comme elles sont. */
export const GUIDE: boolean = true;
/** Les Éclaireurs du café (propositions des membres). `false` retire les entrées, les questions et les envois ; les stickers obtenus et la revue par scripts restent. */
export const ECLAIREURS: boolean = true;
/**
 * « King du comptoir » (src/domain/king.ts) : lundi de la première semaine de compétition (AAAA-MM-JJ). Vide = éteint partout, rien n'est calculé ni affiché.
 * Pour l'activer : remplacer '' par un lundi à venir, après `npm run db:migrate:prod`. Essai local : PUBLIC_KING_FROM=2026-12-21 npm run dev.
 */
export const KING_FROM: string = import.meta.env?.PUBLIC_KING_FROM ?? '';
export const kingOn = (today: string): boolean => KING_FROM !== '' && today >= KING_FROM;
