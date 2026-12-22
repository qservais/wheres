declare namespace App {
  interface Locals {
    /** Utilisateur de la session courante (posé par src/middleware.ts), null si anonyme. */
    user: import('./auth').SessionUser | null;
    /** Lectures déjà lancées pour cette requête (src/lib/once.ts). */
    once?: Map<string, Promise<unknown>>;
  }
}
