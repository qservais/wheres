/** Scan des QR de comptoir : prêt, mis de côté le 24/12/2026. `true` rallume les boutons, la caméra et leurs tests. Un QR déjà imprimé ouvre toujours sa fiche.
 *  À la réactivation, prévoir une entrée dans l'app : le bouton du bandeau y est masqué (app.css, issue 219), il ne reste que ceux du passeport et de l'accueil. */
export const SCANNER: boolean = false;
/** Guide de première ouverture de l'app. `false` l'éteint partout ; l'étape, les autorisations et les alertes de chacun restent comme elles sont. */
export const GUIDE: boolean = true;
/** Les Éclaireurs du café (propositions des membres). `false` retire les entrées, les questions et les envois ; les stickers obtenus et la revue par scripts restent. */
export const ECLAIREURS: boolean = true;
