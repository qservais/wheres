declare namespace App {
  interface Locals {
    /** Utilisateur de la session courante (posé par src/middleware.ts), null si anonyme. */
    user: import('./auth').SessionUser | null;
  }
}
