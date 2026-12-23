# Where's Coffee?

Annuaire de cafés de spécialité, ville par ville, avec un passeport à remplir : tampons par QR au comptoir, stickers, badges, woffees, classement, boutique d'offres. Site : https://wheres.coffee. Dépôt : `qservais/wheres`.

## Stack

Astro 7 en SSR sur Cloudflare Workers (`src/worker.ts`), D1 + Drizzle (`migrations/`), R2 pour les médias, Better Auth (lien magique, Google, code e-mail dans l'app). Tests : `npm test` (vitest + plugin Cloudflare), `npm run test:e2e` (Playwright, mobile d'abord). Déploiement : `npm run deploy`.

## Règles

- Pas d'interface d'administration : publication, modération et données passent par des scripts (`scripts/`).
- Chaque adresse d'une enseigne est un café distinct ; le regroupement est seulement visuel.
- Charte : `src/styles/tokens.css` (riso : Crema, Cobalt, Tomate, Miel ; Bowlby One + Inter). Aucune couleur ni police hors tokens. Les illustrations viennent des kits validés (`public/brand/`), on n'en invente pas.
- Les règles des stickers secrets (`src/secret/scc`) ne sont jamais révélées dans un texte public.
- Textes : français, tutoiement, pas de tiret cadratin.
- Vocabulaire des textes affichés, un mot par chose : « passeport » (jamais « carnet »), « tampon » (visite confirmée sur place), « visite notée » (visite déclarée, jamais « consignée »), « sticker » (récompense, jamais « timbre » ni « badge »).
  « Les prix » pour la liste de prix d'un café (« la carte » est le plan), « Café filtre » pour la pastille, « woffees » expliqués à leur première apparition sur une page (« les points de la maison »).
  Jamais « enseigne » ni « famille » dans un texte public. Les noms de variables et de tables ne changent pas ; `tests/e2e/vocabulaire.spec.ts` échoue si un ancien mot revient.
- Les pages publiques envoient `Cache-Control: public, s-maxage=300` à un invité (`private, no-store` à un membre), mais rien ne les met en cache aujourd'hui : le Worker rend chaque requête. Pour un invité, aucun rendu serveur d'une page publique ne dépend de l'utilisateur, d'un cookie ou de l'User-Agent : c'est ce qui rend le cache activable plus tard (`docs/activer-le-cache-des-pages.md`).

## App mobile (iOS + Android)

Design : `docs/superpowers/specs/2026-12-22-app-mobile-design.md`. Mode d'emploi : `mobile/README.md`.

L'app est une coque Capacitor (`mobile/`) qui charge le site. **Le site est l'app** : une nouveauté web est dans l'app dès son déploiement, sans republier sur les stores.

Quand on ajoute une fonctionnalité web :
1. La coder pour le web, mobile d'abord. Rien de spécifique à l'app côté serveur.
2. Vérifier le rendu en mode app : `npx playwright test --project=app` (ajouter la nouvelle page à `tests/e2e/app-mode.spec.ts`).
3. Ajustements propres à l'app : CSS sous `html[data-app]` dans `src/styles/app.css`.
4. Retour haptique, partage, notification : passer par `src/scripts/native.ts` (ne fait rien hors de l'app).

Une release store n'est nécessaire que pour un nouveau plugin natif, une permission, l'icône ou une montée de version de Capacitor.
