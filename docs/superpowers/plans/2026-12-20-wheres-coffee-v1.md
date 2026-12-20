# Where's Coffee? V1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** construire et mettre en ligne sur `wheres.coffee` la V1 complète de Where's Coffee?. Elle comprend le guide public de Liège, les comptes, le passeport, la revendication des fiches par les propriétaires, l'administration et le bloc Google.

**Architecture :** une seule app Astro SSR sur un Worker Cloudflare. Données dans D1 via Drizzle, photos dans R2, auth Better Auth (Google OAuth et lien magique). Les pages publiques sont rendues côté serveur et mises en cache. Les îlots client sont la carte MapLibre, les boutons d'action, les filtres et l'admin. Google passe par un module `PlaceProvider` : rapprochement côté serveur (admin) et Places UI Kit côté client.

**Stack :** Astro 5 + `@astrojs/cloudflare`, TypeScript strict, Drizzle ORM (dialecte D1), Better Auth, Zod, MapLibre GL JS + tuiles OpenFreeMap, Vitest + `@cloudflare/vitest-pool-workers`, Playwright (e2e mobile), Wrangler.

**Spec :** `docs/superpowers/specs/2026-12-20-wheres-coffee-v1-design.md`. Brief de référence : `~/Downloads/wheres-coffee-brief.html` (en cas de doute, il fait foi). Les exécutants lisent les deux.

## Global Constraints

- Mobile-first : maquettes et tests e2e d'abord en 390×844. Cibles tactiles ≥ 44 px, contraste AA, navigation clavier.
- Palette : `--forest #143D25`, `--cream #F5E9D4`, `--orange #D45C1B` (CTA uniquement), `--espresso #25251D`. Logo 6C et W extraits du brief, sans réinterprétation.
- Routes : `/{lang}/`, `/{lang}/explore/`, `/{lang}/{pays}/{ville}/`, `/{lang}/{pays}/{ville}/{cafe}/`, `/{lang}/claim/{cafe}/`, `/{lang}/owner/`, `/{lang}/passport/`, `/{lang}/favorites/`, (pas d'`/admin/`). Seule `lang = fr` est publiée. Pays et ville en slug : `belgique`, `liege`.
- Jamais de valeur inventée. Un champ absent s'affiche « Non renseigné ». Jamais d'aggregateRating, jamais de donnée Google en base, dans le JSON-LD, le sitemap, les logs ou le cache.
- Données Google : seul `google_place_id` est stocké, avec sa date. Les horaires Google passent uniquement par `<gmp-place-details>` chargé au tap.
- Les clés serveur sont des secrets Wrangler et ne vont jamais dans le dépôt. La clé navigateur Google est restreinte aux referrers `https://wheres.coffee/*` et `http://localhost:4321/*`.
- Visite confirmée si la distance est ≤ 150 m de **nos** coordonnées, à partir d'une position ponctuelle jamais stockée.
- Plafond applicatif Google : 200 appels serveur de rapprochement par jour (compteur D1). Budget de facturation 10 €/mois, alertes à 50/90/100 %.
- Photos tierces : chaque `cafe_media` porte `source_url`, `author`, `platform`, `retrieved_at`. Chaque fiche affiche la mention « Photos : © leurs auteurs, utilisées pour mettre en avant le café. Retrait sur simple demande : contact@wheres.coffee ».
- Éditeur légal : Quentin Servais. Contact : `contact@wheres.coffee`.
- Ni table, ni route, ni UI de paiement, d'abonnement ou de coupon.
- Messages de commit en français, terminés par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **Visite répétée sur le même café :** elle s'ajoute à l'historique, sans incrémenter la collection ni réattribuer First Sip (test en Task 8).
2. **Ajout d'un café à la liste de référence de Liège après l'obtention de Local Legend :** le badge reste acquis (test en Task 8).
3. **Propriétaire validé du café A qui tente un POST d'édition sur le café B :** 403, rien n'est écrit (test en Task 10).
4. **Google indisponible (403/429, Place ID invalide ou absent) :** la fiche s'affiche complète avec nos données et un message « Horaires Google indisponibles » (test en Task 11).
5. **Géolocalisation refusée ou position imprécise (accuracy > 150 m) :** la visite est enregistrée comme « déclarée », sans erreur bloquante (test en Task 7).

---

## Fichiers (vue d'ensemble)

```
astro.config.mjs · wrangler.jsonc · drizzle.config.ts · vitest.config.ts · playwright.config.ts
migrations/0001_init.sql …                    # générées par drizzle-kit, appliquées par wrangler d1
src/db/schema.ts                              # toutes les tables Drizzle
src/db/client.ts                              # getDb(env): DrizzleD1Database
src/lib/geo.ts                                # haversineMeters, bbox
src/lib/i18n.ts                               # t(lang,key), LANGS, PUBLISHED_LANGS
src/lib/seo.ts                                # buildMeta, jsonLd*
src/domain/cafes.ts                           # requêtes cafés/villes publiques
src/domain/collection.ts                      # favoris, visites
src/domain/badges.ts                          # moteur de progression
src/domain/claims.ts                          # revendications, BusinessManager
src/domain/audit.ts                           # logAudit
src/providers/place-provider.ts               # interface PlaceProvider + GooglePlaceProvider + FakePlaceProvider
src/auth/auth.ts · src/auth/guards.ts         # Better Auth, requireUser/requireRole/requireCafeManager
src/middleware.ts
src/components/…  src/layouts/Base.astro  src/styles/tokens.css
src/pages/[lang]/… src/pages/admin/… src/pages/api/…
scripts/extract-brand.mjs                     # extraction des assets du brief
scripts/seed-liege.mjs                        # data/liege/candidats.json validé → SQL seed
data/liege/candidats.json                     # produit par le recensement (en cours)
tests/unit/… tests/integration/… tests/e2e/…
```

---

### Task 0 : Infrastructure Cloudflare et Google Cloud (ops, sous-agent navigateur)

Pas de TDD. Chaque étape se vérifie par une commande.

- [ ] **Étape 1 : connexion Wrangler.** Lancer `npx wrangler login`, puis valider l'écran OAuth dans le Chrome de Quentin (compte « Default account » `50da35b5b35771625e32e0ef005a98de`). Vérification : `npx wrangler whoami` affiche le compte.
- [ ] **Étape 2 : ressources.** `wrangler d1 create wheres-coffee-prod`, `wrangler d1 create wheres-coffee-dev`, `wrangler r2 bucket create wheres-coffee-media`. Noter les IDs dans `wrangler.jsonc` (Task 1).
- [ ] **Étape 3 : zone.** Une fois la zone `wheres.coffee` active (NS moura/sunny déjà posés chez OVH le 20/12), supprimer les A de parking OVH `213.186.33.5` (apex et www), le TXT `1|www.wheres.coffee` et le TXT `3|welcome`. Activer DNSSEC dans Cloudflare, puis poser le DS chez OVH via l'API OVH (`updateDomainDsRecords`). Vérification : `dig +short NS wheres.coffee` renvoie les NS Cloudflare, et `dig DS wheres.coffee` renvoie le DS.
- [ ] **Étape 4 : Email Routing.** Activer Email Routing sur la zone (il remplace les MX OVH) et créer `contact@wheres.coffee` → l'adresse Gmail de Quentin, confirmation par clic dans sa boîte. Activer aussi Email Sending (bêta) pour `noreply@wheres.coffee` (SPF/DKIM posés par Cloudflare). Vérification : statut « Active » dans le dashboard pour les deux.
- [ ] **Étape 5 : Google Cloud** (console dans Chrome). Créer le projet `wheres-coffee`, activer Maps JavaScript API, Places API (New) et Places UI Kit. **Si aucun compte de facturation n'est lié : s'arrêter et le demander à Quentin en modal.** Ensuite :
  - créer la clé `browser-prod` (referrers `https://wheres.coffee/*`, `https://*.workers.dev/*`, `http://localhost:4321/*` ; API Maps JS + Places UI Kit) et la clé `server` (API Places (New) uniquement) ;
  - quotas Places API (New) Text Search à 200/jour, budget 10 €/mois avec alertes 50/90/100 % ;
  - écran de consentement OAuth externe (nom Where's Coffee?, domaine `wheres.coffee`, contact `contact@wheres.coffee`, liens confidentialité `/fr/confidentialite/` et CGU `/fr/conditions/`) ;
  - client OAuth Web avec redirect `https://wheres.coffee/api/auth/callback/google` et `http://localhost:4321/api/auth/callback/google`.
- [ ] **Étape 6 : secrets.** `wrangler secret put` pour `GOOGLE_PLACES_SERVER_KEY`, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `BETTER_AUTH_SECRET` (`openssl rand -base64 32`). La clé `PUBLIC_GOOGLE_MAPS_BROWSER_KEY` va dans `vars`, car elle est restreinte par referrer. Valeurs dev dans `.dev.vars`, ignoré par git. Vérification : `wrangler secret list`.

### Task 1 : Socle Astro, design tokens et identité

**Files :** create `package.json`, `astro.config.mjs`, `wrangler.jsonc`, `tsconfig.json`, `vitest.config.ts`, `src/styles/tokens.css`, `src/layouts/Base.astro`, `src/components/TabBar.astro`, `src/components/Logo.astro`, `scripts/extract-brand.mjs`, `public/brand/*`, `.gitignore`. Test : `tests/e2e/smoke.spec.ts`.

**Interfaces :** Produces `Base.astro` (props `{title, description, canonical, noindex?, ogImage?, jsonLd?: object[], lang}`) et des classes CSS de tokens utilisées par toutes les pages.

- [ ] Étape 1 : `scripts/extract-brand.mjs <brief.html> public/brand/`. Il décode les data URI du bloc ASSETS (logo 6C, W, planche) en PNG, génère favicon 32/180/512 et manifest PWA. Vérifier visuellement les PNG et ne pas annoncer de SVG.
- [ ] Étape 2 : test e2e `smoke`. En viewport 390×844, `/fr/` répond 200, contient le logo (alt « Where's Coffee? ») et une barre d'onglets basse à 4 liens (Explorer, Carte, Passeport, Profil), chacun d'au moins 44 px de haut.
- [ ] Étape 3 : implémenter le socle. Polices : Fraunces (titres) et Inter (UI), auto-hébergées, licence OFL notée dans `public/fonts/LICENSES.md`. Bindings `DB`, `MEDIA`, `vars` dans `wrangler.jsonc`, `compatibility_flags: ["nodejs_compat"]`.
- [ ] Étape 4 : `npm run test:e2e -- smoke` → PASS. Commit.

### Task 2 : Schéma de données et migrations

**Files :** `src/db/schema.ts`, `src/db/client.ts`, `drizzle.config.ts`, `migrations/0001_init.sql`. Test : `tests/integration/schema.test.ts`.

**Interfaces :** Produces les tables. Les noms sont en snake_case SQL ; les IDs sont des TEXT ULID stables, sauf pour les tables Better Auth.
- `countries(id, slug, name_fr, currency, status)` et `cities(id, country_id, slug, name_fr, lat, lon, status, intro_fr, method_fr, updated_at)`.
- `cafes(id, city_id, slug, name, address, postal_code, lat, lon, coords_source, website, instagram, facebook, phone, specialties JSON, tags JSON, price_note NULL, editorial_fr, editorial_author, status ∈ {draft,to_verify,published,temp_closed,closed}, verified_at, created_at, updated_at)`.
- `field_sources(cafe_id, field, source_url, source_type, verified_at)`, `cafe_media(id, cafe_id, r2_key, source_url, author, platform, retrieved_at, alt_fr, status ∈ {active,removed}, position)` et `place_links(cafe_id PK, provider='google', place_id, match_status ∈ {proposed,confirmed,stale}, matched_at, checked_at)`.
- `opening_hours(cafe_id, weekday 0-6, opens, closes, source, verified_at)` et `opening_exceptions(cafe_id, date, closed BOOL, opens, closes, note, source, created_by, status ∈ {pending,approved})`.
- Tables Better Auth : `user` (+ `role` ∈ {user,editor,admin}, `public_name`, `lang`), `session`, `account`, `verification`.
- `favorites(user_id, cafe_id, created_at, PK(user_id,cafe_id))` et `visits(id, user_id, cafe_id, visited_on, confirmation ∈ {declared,confirmed}, note_private, photo_r2_key, created_at)`.
- `collections(id, slug, kind ∈ {city_reference,editorial}, city_id, version, title_fr)` et `collection_items(collection_id, version, cafe_id)`.
- `user_badges(user_id, badge_id, rule_version, awarded_at, PK(user_id,badge_id))`.
- `business_claims(id, cafe_id, user_id, role, pro_email, proof_type ∈ {domain_challenge,phone_callback,document}, proof_ref, challenge_token, status ∈ {pending,verified,refused,disputed,revoked}, reviewer_id, reason, created_at, decided_at)` et `business_managers(cafe_id, user_id, granted_at, revoked_at)`.
- `edit_requests(id, cafe_id, user_id, field, old_value, new_value, sensitive BOOL, status, created_at, decided_by)`.
- `audit_log(id, actor_id, action, entity, entity_id, payload JSON, created_at)` et `api_usage(day TEXT, api TEXT, count INT, PK(day,api))`.
- `getDb(env: Env): DrizzleD1Database<typeof schema>`.

- [ ] Étape 1 : test d'intégration (pool workers et D1 local). Les migrations s'appliquent. L'insertion de deux `favorites` identiques échoue. `cafes.status` refuse `'open'`.
- [ ] Étape 2 : FAIL → écrire le schéma, `npx drizzle-kit generate` → PASS. Commit.

### Task 3 : Seed Liège

**Files :** `scripts/seed-liege.mjs`, `data/liege/selection.json` (slugs cochés par Quentin), `migrations/seed/liege.sql` (généré). Test : `tests/unit/seed.test.ts`.

**Interfaces :** Consumes `data/liege/candidats.json` (format du recensement). Produces `buildSeedSql(candidats, selection): string`.

- [ ] Étape 1 : tests. Seuls les slugs de `selection.json` passent en `published`, les autres en `draft`. Un champ `null` reste `NULL`, sans chaîne vide. Chaque source produit une ligne `field_sources`. La collection `liege-reference` v1 contient exactement la sélection. L'éditorial est signé « La rédaction Where's Coffee? ».
- [ ] Étape 2 : implémenter. Les photos candidates sont téléchargées vers R2 (`cafes/{id}/{n}.webp`, 1200 px max) avec leurs crédits, et seulement si `url_image` est directement accessible.
- [ ] Étape 3 : PASS, `wrangler d1 execute wheres-coffee-dev --local --file migrations/seed/liege.sql`. Commit.
- *Bloquant :* `selection.json` attend la validation de Quentin, en modal, sur la liste du recensement.

### Task 4 : Pages publiques (accueil, guide ville, fiche café)

**Files :** `src/domain/cafes.ts`, `src/pages/[lang]/index.astro`, `src/pages/[lang]/[pays]/[ville]/index.astro`, `src/pages/[lang]/[pays]/[ville]/[cafe].astro`, `src/components/CafeCard.astro`, `CafeFacts.astro`, `PhotoCredit.astro`, `NotFilled.astro`. Tests : `tests/integration/cafes.test.ts`, `tests/e2e/public.spec.ts`.

**Interfaces :** Produces `listPublishedCafes(db, {citySlug, tags?: string[], q?: string}): Promise<CafeSummary[]>`, `getCafe(db, citySlug, cafeSlug): Promise<CafeDetail|null>` (renvoie uniquement `published`, `temp_closed` et `closed` ; 404 sinon) et `getCity(db, countrySlug, citySlug)`.

- [ ] Étape 1 : tests d'intégration. `listPublishedCafes` exclut `draft` et `to_verify`. Le filtre `tags:['brunch']` ne garde que les cafés tagués. `q` cherche dans le nom et l'adresse, sans tenir compte des accents.
- [ ] Étape 2 : tests e2e mobile.
  - La fiche montre « Non renseigné » pour un téléphone null, la date de vérification et la mention photos.
  - Une fiche `temp_closed` affiche un bandeau « Temporairement fermé ».
  - L'accueil a un champ de recherche ville et un bouton « Autour de moi » qui ne demande la position qu'au clic.
- [ ] Étape 3 : implémenter. Cache : `Cache-Control: public, s-maxage=300` sur les pages publiques, `private, no-store` dès qu'une session existe. PASS. Commit.

### Task 5 : Explorer (liste et carte synchronisées, filtres)

**Files :** `src/pages/[lang]/explore.astro`, `src/components/ExploreMap.tsx` (îlot, `client:visible`), `src/components/Filters.astro`, `src/pages/api/cafes.json.ts`, `src/lib/geo.ts`. Tests : `tests/unit/geo.test.ts`, `tests/e2e/explore.spec.ts`.

**Interfaces :** Produces `haversineMeters(a:{lat,lon}, b:{lat,lon}): number` et `GET /api/cafes.json?city=&tags=&near=lat,lon` → `{cafes: CafeSummary & {distance_m?}[]}`. Les paramètres `near` ne sont jamais loggés.

- [ ] Étape 1 : tests. Entre Place Saint-Lambert (50.6455, 5.5734) et la gare des Guillemins (50.6245, 5.5668), la distance vaut 2 390 m ± 30. L'e2e vérifie qu'un filtre met à jour liste et marqueurs, que la liste reste utilisable si MapLibre échoue, et que les URL à facettes portent `noindex`.
- [ ] Étape 2 : implémenter. MapLibre avec style OpenFreeMap « positron » et attribution OSM visible. Marqueur = W. Le tap sur un marqueur sélectionne la carte de liste. PASS. Commit.

### Task 6 : Authentification et rôles

**Files :** `src/auth/auth.ts`, `src/auth/guards.ts`, `src/middleware.ts`, `src/pages/api/auth/[...all].ts`, `src/pages/[lang]/connexion.astro`, `src/lib/email.ts`. Test : `tests/integration/auth.test.ts`.

**Interfaces :** Produces `requireUser(ctx): User` (redirige vers `/fr/connexion/?next=`), `requireRole(ctx, 'editor'|'admin')`, `requireCafeManager(ctx, cafeId)` (403 sinon), ainsi que `Astro.locals.user | null`. `sendMail({to, subject, html})` passe par le binding Cloudflare Email Sending (`send_email`, expéditeur `noreply@wheres.coffee`), configuré sur la zone en Task 0. S'il n'est pas disponible, le sous-agent s'arrête et le signale : pas de compte tiers sans accord.

- [ ] Étape 1 : tests. Sans session, `/fr/passport/` redirige vers la connexion. Un `user` qui ouvre `/admin/` reçoit 403. Un lien magique expiré (> 15 min) est refusé. La session est un cookie `HttpOnly; Secure; SameSite=Lax`.
- [ ] Étape 2 : implémenter Better Auth (adaptateur Drizzle D1, plugins `magicLink`, provider `google`), puis rate limiting de l'auth à 5 req/min/IP. PASS. Commit.

### Task 7 : Favoris et visites

**Files :** `src/domain/collection.ts`, `src/pages/api/favorites.ts`, `src/pages/api/visits.ts`, `src/components/CafeActions.tsx`, `src/pages/[lang]/favorites.astro`. Test : `tests/integration/collection.test.ts`.

**Interfaces :** Produces `toggleFavorite(db, userId, cafeId): Promise<boolean>`, `addVisit(db, userId, {cafeId, visitedOn, notePrivate?, photo?, position?: {lat, lon, accuracy}}): Promise<Visit>` (calcule `confirmation` puis jette `position`) et `listVisits(db, userId)`.

- [ ] Étape 1 : tests.
  - Une position à 100 m avec accuracy 20 donne `confirmed`.
  - Une position à 400 m donne `declared`.
  - Sans position, ou avec accuracy > 150, on obtient `declared` sans erreur. *(Review Focus 5)*
  - Aucune colonne ni log ne contient la latitude de l'utilisateur.
  - Une photo > 8 Mo ou hors jpeg/png/webp/heic donne 422.
  - `note_private` n'apparaît dans aucune réponse publique.
- [ ] Étape 2 : implémenter (photo → R2 `visits/{userId}/{ulid}`, privée, servie par une route authentifiée). PASS. Commit.

### Task 8 : Passeport et badges

**Files :** `src/domain/badges.ts`, `src/pages/[lang]/passport.astro`, `src/components/Stamp.astro`, `src/components/PassportStats.astro`. Test : `tests/unit/badges.test.ts`.

**Interfaces :** Produces `BADGE_RULES` (version 1) et `evaluateBadges(db, userId): Promise<{awarded: string[], progress: Record<string,{current,target}>}>`. Le premier insère dans `user_badges` et n'en supprime jamais. Règles v1 :
- `first-sip` : ≥ 1 café distinct visité.
- `local-legend:{city}` : tous les cafés de la collection `city_reference` de la ville, dans la version courante au moment de l'évaluation. Un badge acquis est conservé.
- `coffee-traveller` : ≥ 5 villes distinctes avec au moins une visite.
- `hidden-gems` : ≥ 5 cafés de la collection éditoriale `hidden-gems`.
- `espresso-explorer` : ≥ 50 cafés distincts.

- [ ] Étape 1 : tests.
  - 3 visites du même café donnent 1 café dans la collection, 3 visites dans l'historique et un seul First Sip. *(Review Focus 1)*
  - Avec 12/12 cafés de Liège v1, Local Legend est attribué. Un 13e café ajouté en v2 n'enlève pas le badge, et la progression affiche 12/13. *(Review Focus 2)*
  - Les visites `declared` comptent autant que les `confirmed` (le brief demande de distinguer, pas de pénaliser).
- [ ] Étape 2 : implémenter, puis la page passeport (compteurs cafés/villes/pays, carnet de villes « 8/12 », tampons W par ville, historique). Pas de vocabulaire enfantin. PASS. Commit.

### Task 9 : Revendication (parcours propriétaire)

**Files :** `src/domain/claims.ts`, `src/pages/[lang]/claim/[cafe].astro`, `src/pages/api/claims.ts`, `src/pages/.well-known/wheres-coffee-claim.ts`. Test : `tests/integration/claims.test.ts`.

**Interfaces :** Produces `createClaim(db, userId, cafeId, {role, proEmail, proofType, proofRef?}): Promise<Claim>` (génère `challenge_token` pour `domain_challenge`), `checkDomainChallenge(claim): Promise<boolean>` (cherche le token dans le TXT `_wheres-coffee.{domaine officiel}` via DoH Cloudflare, ou dans le fichier `https://{domaine officiel}/.well-known/wheres-coffee.txt`) et `decideClaim(db, reviewerId, claimId, status, reason)` (crée ou révoque `business_managers` et journalise).

- [ ] Étape 1 : tests.
  - Une seconde demande `pending` du même utilisateur sur le même café donne 409.
  - Deux utilisateurs différents peuvent tous deux être vérifiés (multi-gestionnaires).
  - `revoked` retire l'accès immédiatement.
  - `refused` exige une raison.
  - Une connexion Google seule ne crée aucun droit.
  - Un justificatif document est stocké en R2 `claims/` et sa référence est supprimée 90 jours après la décision (cron).
- [ ] Étape 2 : implémenter. Badge « Établissement revendiqué » affiché uniquement si au moins un manager est actif. PASS. Commit.

### Task 10 : Espace propriétaire

**Files :** `src/pages/[lang]/owner/index.astro`, `src/pages/[lang]/owner/[cafe].astro`, `src/pages/api/owner/[cafe].ts`. Test : `tests/integration/owner.test.ts`.

**Interfaces :** Consumes `requireCafeManager`. Produces `submitOwnerEdit(db, userId, cafeId, patch)`. Champs factuels (horaires, exceptions, site, téléphone, photos avec attestation de droits) : appliqués directement, avec `field_sources.source_type='owner'`. Champs sensibles (`name`, `address`, `lat`, `lon`) : `edit_requests` en attente de modération. Tout est journalisé.

- [ ] Étape 1 : tests.
  - Le manager de A qui POSTe sur B reçoit 403, sans écriture. *(Review Focus 3)*
  - Un changement de nom crée une `edit_request` et la fiche publique ne change pas.
  - Une exception « fermé le 24/12 » s'affiche sur la fiche.
  - Le propriétaire ne peut lire ni visites, ni favoris, ni notes.
- [ ] Étape 2 : implémenter. PASS. Commit.

### Task 11 : PlaceProvider Google

**Files :** `src/providers/place-provider.ts`, `src/components/GooglePlaceBlock.astro` (+ script îlot), `src/pages/api/admin/place-match.ts`. Test : `tests/unit/place-provider.test.ts`, `tests/e2e/google-block.spec.ts`.

**Interfaces :** Produces `interface PlaceProvider { searchCandidates(q: {name, address, city}): Promise<{placeId, displayName, formattedAddress}[]> }`, avec `GooglePlaceProvider(env, db)` (POST `https://places.googleapis.com/v1/places:searchText`, `X-Goog-FieldMask: places.id,places.displayName,places.formattedAddress`, incrémente `api_usage` et lève `QuotaExceeded` au-delà de 200/jour) et `FakePlaceProvider`. Côté client, `<GooglePlaceBlock placeId>` charge Maps JS + UI Kit (`gmp-place-details-compact` / horaires) au tap sur « Voir les horaires Google », avec attribution Google intacte.

- [ ] Étape 1 : tests.
  - La 201e requête du jour lève `QuotaExceeded` sans appel réseau.
  - Une réponse 403 ou 429 renvoie une erreur typée, sans log du corps de réponse.
  - Le payload stocké ne contient que `place_id`.
  - E2E : avec `PUBLIC_GOOGLE_MAPS_BROWSER_KEY` invalide ou un placeId inconnu, la fiche reste complète et affiche « Horaires Google indisponibles ». *(Review Focus 4)*
  - Aucun script Google n'est chargé avant le tap.
- [ ] Étape 2 : implémenter. Un cron hebdomadaire marque `stale` les place_links `checked_at` de plus de 12 mois. PASS. Commit.

### Task 12 : Opérations via Claude (remplace l'admin UI, décision de Quentin du 20/12)

Pas d'interface `/admin/`. Les opérations passent par des scripts lancés par Claude contre D1 (`--remote` en prod).

**Files :** `scripts/ops/*.mjs` (`publish-cafe`, `set-status`, `decide-claim`, `remove-media`, `match-place`, `confirm-place`, `set-role`, `list-claims`, `list-edits`, `decide-edit`), `src/domain/audit.ts`. Test : `tests/integration/ops.test.ts`.

**Interfaces :** chaque script appelle les fonctions de domaine (`decideClaim`, `submitOwnerEdit`…) via une petite CLI `node scripts/ops/<cmd>.mjs --env dev|prod ...`. Elles s'exécutent en SQL via `wrangler d1 execute` (et R2 via `wrangler r2 object delete`), et chaque mutation écrit `audit_log` avec `actor_id='claude-ops'`. `logAudit(db, actorId, action, entity, entityId, payload)`.

- [ ] Étape 1 : tests.
  - `decide-claim` verified crée `business_managers`.
  - `remove-media` passe le média à `removed` et supprime l'objet R2.
  - `match-place` affiche les candidats sans rien écrire.
  - `confirm-place` écrit `place_links`.
  - La détection de doublon signale un nom normalisé identique à moins de 50 m.
  - Chaque mutation écrit `audit_log`.
- [ ] Étape 2 : implémenter. Notifications par e-mail à `contact@wheres.coffee` pour chaque nouvelle revendication, nouvelle `edit_request` et demande de retrait, afin que Quentin sache quoi demander à Claude. PASS. Commit.

### Task 13 : SEO, pages légales et compte

**Files :** `src/lib/seo.ts`, `src/pages/sitemap.xml.ts`, `src/pages/robots.txt.ts`, `src/pages/[lang]/mentions-legales.astro`, `confidentialite.astro`, `conditions.astro`, `methode.astro`, `src/pages/[lang]/profil.astro`, `src/pages/api/account/export.ts`, `src/pages/api/account/delete.ts`. Test : `tests/integration/seo.test.ts`, `tests/integration/account.test.ts`.

**Interfaces :** Produces `jsonLdCafe(cafe): object` (`CafeOrCoffeeShop` construit uniquement à partir de nos champs non nuls, sans `aggregateRating` ni `review`), `jsonLdBreadcrumb`, `jsonLdArticle(guide)` et `jsonLdWebSite`.

- [ ] Étape 1 : tests.
  - Le sitemap ne liste que les villes et cafés `published`, plus les pages statiques.
  - `robots.txt` interdit `/admin/`, `/api/`, `/fr/passport/`, `/fr/favorites/`, `/fr/claim/` et `/fr/owner/`, qui portent aussi `noindex`.
  - Aucun JSON-LD ne contient `aggregateRating`.
  - Pas de `hreflang` tant que seule la langue FR est publiée.
  - L'export de compte renvoie un JSON avec profil, favoris, visites et badges.
  - La suppression efface l'utilisateur, ses visites, ses photos R2 et ses sessions, et anonymise `audit_log.actor_id`.
- [ ] Étape 2 : implémenter. Mentions légales : éditeur Quentin Servais, contact, hébergeur Cloudflare, et la clause photos de la spec. Page « Méthode » : critères de sélection, sources, date, signature « La rédaction ». Guide Liège : `cities.intro_fr` et `method_fr`. PASS. Commit.

### Task 14 : Mise en ligne et vérification

- [ ] Étape 1 : `wrangler d1 migrations apply wheres-coffee-prod --remote`, puis le seed prod.
- [ ] Étape 2 : `npm run build && wrangler deploy`, puis custom domains `wheres.coffee` et `www.wheres.coffee` (redirection 301 www → apex via une Redirect Rule).
- [ ] Étape 3 : vérification prod. `curl -sI https://wheres.coffee/fr/` renvoie 200. Playwright e2e complet en `BASE_URL=https://wheres.coffee`. Lighthouse mobile ≥ 90 en performance, accessibilité et SEO sur l'accueil, le guide Liège et une fiche.
- [ ] Étape 4 : Search Console (propriété domaine via TXT Cloudflare) et Bing Webmaster, soumission du sitemap.
- [ ] Étape 5 : `README.md` avec lancement local, variables d'environnement, commandes de seed et de déploiement, et limites constatées. Commit et push.

## Ordre et parallélisme

- **En parallèle dès maintenant :** Task 0 (ops navigateur), recensement Liège (en cours), Task 1 puis Task 2.
- **Ensuite, en parallèle sur le schéma :** Tasks 4-5 (public), 6 → 7 → 8 (compte, puis collection et passeport), 11 (Google).
- **Puis :** 9 → 10 (claims, owner), 12 (admin), 13 (SEO, légal).
- **Task 3** : Quentin a validé de publier **tous** les candidats (+ Yosh Club), après revérification des fiches à vérifier. **Task 14** vient en dernier.
- Un seul sous-agent écrit à la fois dans un même fichier. Les tâches parallèles touchent des dossiers distincts (`src/pages/[lang]/explore*` vs `src/domain/badges.ts`, etc.). `src/db/schema.ts` est figé après la Task 2 : tout ajout passe par une nouvelle migration et une revue.
