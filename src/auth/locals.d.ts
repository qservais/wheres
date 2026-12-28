declare namespace App {
  interface Locals {
    /** Utilisateur de la session courante (posé par src/middleware.ts), null si anonyme. */
    user: import('./auth').SessionUser | null;
    /** Un cookie de session est là mais sa lecture a échoué : `user` est null sans que le membre soit déconnecté. */
    authDown?: boolean;
    /** Ouverture de la session courante (connexion), pour les gestes qui exigent une connexion récente. */
    sessionStart?: Date;
    /** Lectures déjà lancées pour cette requête (src/lib/once.ts). */
    once?: Map<string, Promise<unknown>>;
    /** La page a quelque chose à annoncer une seule fois : jamais préparée d'avance (src/scripts/tab-ahead.ts). */
    live?: boolean;
    /** Une écriture qui ne change rien de ce que les pages montrent (un signal) : les écrans gardés par le routeur restent valables. */
    silent?: boolean;
  }
}

/** Version du site, posée à la compilation (astro.config.mjs) : le routeur recharge quand elle change. */
declare const __WC_BUILD__: string;
