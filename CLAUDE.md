# Where's Coffee?

Annuaire de cafés de spécialité, ville par ville, avec un passeport à remplir : tampons par QR au comptoir, stickers, badges, woffees, classement, boutique d'offres. Site : https://wheres.coffee. Dépôt : `qservais/wheres`.

## Stack

Astro 7 en SSR sur Cloudflare Workers (`src/worker.ts`), D1 + Drizzle (`migrations/`), R2 pour les médias, Better Auth (lien magique, Google, code e-mail dans l'app, Apple et Google natifs sur iPhone). Tests : `npm test` (vitest + plugin Cloudflare), `npm run test:e2e` (Playwright, mobile d'abord). Déploiement : `npm run deploy`.

## Règles

- Espace de gestion (`/fr/profil/gestion/`, rôle `admin`) : les propositions des Éclaireurs seulement. Le reste (publication, données, avis) passe par des scripts (`scripts/`), qui restent aussi le secours. Toute page ou route de gestion appelle `requireAdmin`.
- Chaque adresse d'une enseigne est un café distinct ; le regroupement est seulement visuel.
- Charte : `src/styles/tokens.css` (riso : Crema, Cobalt, Tomate, Miel ; Bowlby One + Inter). Aucune couleur ni police hors tokens. Les illustrations viennent des kits validés (`public/brand/`), on n'en invente pas.
- Café partenaire : un seul SVG signature, tiré d'un élément réel du lieu, pour l'offre, le bon et la planche. Le déposer tel quel dans `public/brand/stickers/partenaires/` et ajouter une ligne à `PARTNER_STICKERS` (`src/lib/stickers.ts`) ; sans ligne, l'offre ne promet pas de sticker. Le sticker s'acquiert au premier échange et ne se perd jamais. Pourcentages affichés via `offerText` : « −5% », sans espace.
- Les règles des stickers secrets (`src/secret/scc`) ne sont jamais révélées dans un texte public.
- Les Éclaireurs du café : les membres proposent, la rédaction tranche avec `scripts/ops/contributions.ts` (mode d'emploi : `docs/eclaireurs.md`). Interrupteur `ECLAIREURS` dans `src/lib/features.ts`. Aucun woffee, aucun effet sur le classement.
- Textes : français, tutoiement, pas de tiret cadratin.
- Vocabulaire des textes affichés, un mot par chose : « passeport » (jamais « carnet »), « tampon » (visite confirmée sur place), « visite notée » (visite déclarée, jamais « consignée »), « sticker » (récompense, jamais « timbre » ni « badge »).
  « Offres » à la boutique, « Mes bons » dans le portefeuille (jamais « bon comptoir »), « Partenaires » pour les stickers des cafés partenaires.
  « Les prix » pour la liste de prix d'un café (« la carte » est le plan), « Café filtre » pour la pastille, « woffees » expliqués à leur première apparition sur une page (« les points de la maison »).
  Jamais « enseigne » ni « famille » dans un texte public. Les noms de variables et de tables ne changent pas ; `tests/e2e/vocabulaire.spec.ts` échoue si un ancien mot revient.
- Les pages publiques envoient `Cache-Control: public, s-maxage=300` à un invité (`private, no-store` à un membre), mais rien ne les met en cache aujourd'hui : le Worker rend chaque requête. Pour un invité, aucun rendu serveur d'une page publique ne dépend de l'utilisateur, d'un cookie ou de l'User-Agent : c'est ce qui rend le cache activable plus tard (`docs/activer-le-cache-des-pages.md`).

## Tests et mise en prod

- Mouvement : chaque ouverture, fermeture, apparition de photo et changement d'état est animé dans le langage de l'intro (aplat qui monte, bord net, papier qui se pose), sortie comprise, jamais un simple fondu. La preuve se fait image par image dans Playwright WebKit en plus de Chromium : Safari fige la page quittée dès qu'une navigation part, et un popover y disparaît d'un coup sans `src/scripts/sheet-exit.ts`.
- Tests connectés : sans `PASSPORT_COOKIE` et `REVEAL_COOKIE` (deux comptes différents), une quarantaine de tests e2e sont ignorés en silence. Dans une copie neuve du dépôt (sans `.dev.vars`), `npx tsx scripts/e2e-prepare.ts` fabrique base, photos et comptes, et écrit les deux valeurs dans `.wrangler/e2e.env`. À chaque PR, `.github/workflows/web.yml` fait la même chose et refuse de tourner sans elles.
- Plusieurs worktrees : chacun a son `node_modules` copié (`cp -cR`, instantané et sans place sur Mac ; à travers des liens, `ClientRouter` ne compile pas en dev), son `.wrangler/state/v3/{d1,r2,kv}` copié, son port. Une seule branche à la fois ajoute une migration.
- `npm run build` avant de fusionner : le serveur de dev, les tests et `astro check` laissent passer du CSS que le build de prod refuse.
- Mise en prod, dans cet ordre et depuis un worktree propre calé sur `origin/main` : `npm run db:migrate:prod` s'il y a une migration (le code lit les nouvelles colonnes), `npx wrangler d1 execute DB --remote --env production --file migrations/seed/liege.sql` si les données de `data/liege/` ont changé (rejouable, protège les fiches tenues par un gérant), puis `npm run deploy`. Vérifier ensuite : URL du sitemap en 200, erreurs JS dans WebKit, mode app (User-Agent `WheresCoffeeApp/1.0 (ios)`).

## Navigation

`docs/v2.1-navigation.md`. Un seul document pour toute la visite : `src/scripts/router.ts` échange `<main>` et garde les écrans quittés en vie.

- Un script de page ou de composant se branche avec `mount(sélecteur, (el, gone) => …)` (`src/scripts/screen.ts`) : du code au premier niveau ne tournerait qu'une fois. Tout écouteur posé hors de `el`, minuteur ou caméra s'arrête avec `gone`.
- Un écouteur `click` ou `submit` sur `document` qui prend la main se pose en capture, sinon le routeur passe avant.
- Un formulaire qui change le compte (connexion, déconnexion, suppression) porte `data-astro-reload`. Une route qui écrit répond par une redirection ou du JSON.
- Une page qui attribue quelque chose à l'ouverture pose `Astro.locals.live`.

## App mobile (iOS + Android)

Design : `docs/superpowers/specs/2026-12-22-app-mobile-design.md`. Mode d'emploi : `mobile/README.md`.

L'app est une coque Capacitor (`mobile/`) qui charge le site. **Le site est l'app** : une nouveauté web est dans l'app dès son déploiement, sans republier sur les stores.

Quand on ajoute une fonctionnalité web :
1. La coder pour le web, mobile d'abord. Rien de spécifique à l'app côté serveur.
2. Vérifier le rendu en mode app : `npx playwright test --project=app` (ajouter la nouvelle page à `tests/e2e/app-mode.spec.ts`).
3. Ajustements propres à l'app : CSS sous `html[data-app]` dans `src/styles/app.css`.
4. Retour haptique, partage, notification : passer par `src/scripts/native.ts` (ne fait rien hors de l'app).

Une release store n'est nécessaire que pour un nouveau plugin natif, une permission, l'icône ou une montée de version de Capacitor.
