# Where's Coffee? — V1 design

Date : 20/12/2026 · Brief de référence : `~/Downloads/wheres-coffee-brief.html` (rév. 1, 20/12/2026). Ce document complète le brief et ne le remplace pas. En cas de doute sur une règle produit, Google ou SEO, c'est le brief qui fait foi.

## Intention

Un guide éditorial indépendant des meilleurs cafés, ville par ville. Le SEO amène les visiteurs, le **Coffee Passport** (visites, tampons, progression) les fait revenir. Le site est mobile-first : on l'utilise surtout dans la rue, pour choisir où aller et consigner sa visite sur place. Il est international dès la structure (FR d'abord) et entièrement gratuit en V1.

## Décisions de Quentin

- **V1 complète avant la première mise en ligne** : tout le périmètre P0 du brief (public, comptes, passeport, admin, revendication propriétaires, Google), et non un guide seul livré en premier.
- **Ville de départ : Liège.** Maastricht et Bruxelles viendront après.
- **Sélection des cafés :** Claude recense via des sous-agents, Quentin valide la liste avant toute publication.
- **Stack : approche A** (ci-dessous).
- **Infra entièrement gérée par Claude** : projet Google Cloud et API, Cloudflare (nouveau projet), DNS du domaine OVH `wheres.coffee` (déjà acheté). Quentin n'intervient que pour se connecter (OAuth navigateur) et pour tout ce qui est payant (compte de facturation Google).
- Questions à Quentin : toujours en modal.
- **Avis éditoriaux et guide** : rédigés par Claude à partir des sources citées, présentation factuelle (ce que propose le lieu, son style), signés « La rédaction Where's Coffee? », sans prétendre à une dégustation. Un avis vécu de Quentin pourra s'y ajouter plus tard.
- **DNS** : bascule OVH → Cloudflare **tout de suite**, sans attendre la fin de la V1. La zone OVH ne contient que le parking par défaut et des MX OVH. Le site public est mis en ligne dès qu'il est prêt.
- **Éditeur légal** : Quentin Servais (personne physique). Contact : `contact@wheres.coffee`, redirigé vers sa boîte via Cloudflare Email Routing, qui remplace les MX OVH par défaut, aujourd'hui inutilisés. *(Choix de Claude.)*
- **Photos** : extraites des sites officiels et des réseaux sociaux des cafés. Chaque photo est créditée et sourcée (URL, compte, date). Une mention légale sur chaque fiche et dans les mentions légales indique que les photos appartiennent à leurs auteurs, qu'elles servent uniquement à mettre le café en avant, et qu'un e-mail à `contact@wheres.coffee` suffit pour les faire retirer. Retrait admin en un clic. *Risque assumé par Quentin : droit d'auteur et CGU des réseaux sociaux ; la mention ne vaut pas autorisation.*

## Objectifs / non-objectifs / anti-objectifs

**Objectifs V1.** Le parcours public (recherche → ville → café). Le parcours connecté (favori → visite → passeport, tampons et progression). Le parcours propriétaire (revendiquer → preuve → validation → gérer sa fiche et ses horaires). L'administration (créer, éditer, vérifier et publier un lieu, associer un Place ID, traiter revendications et litiges). SEO technique complet. Accessibilité. Export et suppression de compte.

**Non-objectifs (exclus V1, cf. brief).** Paiements, abonnements, coupons, avantages, portail marchand, classement sponsorisé, app native. Les défis, collections publiques partageables et classements d'explorateurs relèvent de P1, après P0.

**Anti-objectifs (échec même si ça « marche »).**
- Une donnée inventée : horaire, prix, note, avis ou photo présentée comme réelle.
- Une donnée Google copiée en base, dans le SEO ou dans un log.
- Un look d'annuaire générique ou de jeu pour enfants.
- Une position GPS ou une note privée publiée par défaut.
- Un appel Google facturé sans plafond.
- Des pages ville ou café vides indexées.

## Approches considérées

| | Approche | Compromis |
|---|---|---|
| **A (retenue)** | Astro SSR sur Cloudflare Workers + D1 + R2 + Better Auth, carte MapLibre/OSM, Places UI Kit pour le bloc Google | Un seul fournisseur (Cloudflare, déjà utilisé par Quentin), coût quasi nul, HTML serveur pour le SEO. Pas de PostGIS : une requête par zone (bbox) suffit à l'échelle d'une ville. |
| B | Next.js (OpenNext/Cloudflare) + Neon Postgres/PostGIS | Vrai géospatial, mais deuxième fournisseur et build Workers plus lourd, sans besoin réel. |
| C | Astro + Supabase (auth, Postgres, stockage) | Auth et RLS prêtes, mais compte supplémentaire, base hors Cloudflare et pause en cas d'inactivité sur l'offre gratuite. |

Pourquoi A : c'est l'infra que Quentin maîtrise déjà (Cloudflare, D1 dans jecuisinequoi). Elle couvre SSR, API, base, stockage et cron sur un seul compte. Remarque : jecuisinequoi est en Next.js (export statique) et non en Astro. Astro est choisi ici parce que les pages publiques sont surtout du contenu, avec des îlots interactifs (carte, passeport, admin).

## Architecture (approche A)

- **App** : un projet Astro (`output: 'server'`, adaptateur Cloudflare), TypeScript, déployé comme Worker `wheres-coffee` sur `wheres.coffee` (+ redirection `www`). Préproduction sur `*.workers.dev`.
- **Pages publiques** rendues côté serveur et mises en cache à l'edge. Îlots client légers : carte, boutons favori et visite, filtres. Tout le contenu et tous les liens restent accessibles sans JS.
- **Base** : D1 (`wheres-coffee-prod`, `wheres-coffee-dev`), migrations SQL versionnées (`wrangler d1 migrations`). Le modèle de données suit la section « Modèle de données minimal » du brief, sans tables transactionnelles.
- **Photos** : R2 (`wheres-coffee-media`), uploads contrôlés côté serveur (type, poids, dimensions), variantes optimisées. Droits et source enregistrés par image.
- **Auth** : Better Auth sur D1, sessions en cookie httpOnly. Deux méthodes : « Continuer avec Google » (client OAuth dans le même projet Google Cloud) et lien magique par e-mail. Rôles : `user`, `owner` (par établissement, via `BusinessManager`), `editor`, `admin`. Tous les contrôles se font côté serveur, au niveau de la donnée.
- **Envoi d'e-mails** (lien magique, notifications de revendication) : Cloudflare Email Service si disponible sur le compte, sinon Resend en offre gratuite. *À trancher par le builder ; créer un compte tiers nécessite l'accord de Quentin.*
- **Carte** : MapLibre GL + tuiles OSM vectorielles gratuites (OpenFreeMap ou équivalent compatible), avec attribution OSM. Marqueur = monogramme W. Les coordonnées affichées sont **les nôtres**, jamais celles de Google.
- **Google** : module `PlaceProvider`.
  - *Rapprochement* (admin uniquement) : Places API (New) Text Search ciblée, avec un masque de champs minimal (`places.id,places.displayName,places.formattedAddress`). Validation humaine, puis seul le Place ID est stocké (`PlaceLink`, avec date). Rafraîchissement des Place IDs de plus de 12 mois.
  - *Affichage* : composant Places UI Kit `gmp-place-details` / horaires sur la fiche café, chargé à la demande (au tap sur « Horaires Google » ou à l'entrée dans le viewport), avec clé navigateur restreinte (referrers `wheres.coffee`, API UI Kit et Maps JS uniquement). Aucun appel Google pendant le rendu SEO.
  - Erreurs 403/429, lieu fermé ou déménagé, Place ID obsolète, service coupé : la fiche reste complète avec nos données seules.
- **Garde-fous de coût Google** : quotas journaliers par API dans la console, budget et alertes sur le compte de facturation, et un plafond applicatif (compteur D1 des appels serveur de rapprochement, refus au-delà d'un seuil). Le budget seul ne coupe pas la facturation : les quotas sont la vraie limite.
- **Clés** : séparées dev/prod et navigateur/serveur. Les clés serveur sont des secrets Worker (`wrangler secret`), jamais dans le dépôt.
- **i18n** : routes `/{lang}/…` (FR seul publié ; EN/NL/DE prêts dans la structure, non publiés tant qu'ils ne sont pas traduits). Pas de hreflang vers des pages inexistantes.
- **Routes** : celles du tableau « Architecture fonctionnelle » du brief, avec pays/ville en slug (`/fr/belgique/liege/…`).

## Parcours et règles clés (rappel du brief, à respecter tels quels)

- Exploration sans compte. La géolocalisation n'est demandée que sur action volontaire (« Autour de moi »), de façon ponctuelle, jamais en continu.
- Une visite est **déclarative** par défaut. Elle devient « confirmée » si l'utilisateur accepte une vérification de proximité ponctuelle au moment de la consigner : position à moins de ~150 m de nos coordonnées. La position n'est pas stockée, seul le statut l'est.
- Un café distinct compte une fois dans la collection, les visites répétées restent dans l'historique. Les badges suivent le tableau du brief (First Sip, Local Legend, Coffee Traveller, Hidden Gems, Espresso Explorer), avec des règles versionnées. Local Legend s'appuie sur une liste de référence versionnée : un nouveau café ne fait pas perdre le badge.
- Notes et photos de visite sont privées par défaut.
- Revendication : rôle, e-mail pro et preuve (challenge DNS/fichier sur le domaine officiel, ou rappel sur un numéro vérifié indépendamment, ou justificatif examiné). Statuts : en attente, vérifiée, refusée, contestée, révoquée. Plusieurs gestionnaires possibles. Les modifications sensibles (nom, adresse) sont modérées et journalisées. Un propriétaire ne touche jamais aux avis, au classement ni aux visites.
- Statuts des fiches : brouillon, à vérifier, publié, temporairement fermé, définitivement fermé. Provenance et date de vérification par champ (`FieldSource`). Une donnée absente s'affiche « Non renseigné », jamais une valeur inventée.

## Contenu Liège

1. Des sous-agents recensent les coffee shops et cafés de spécialité de Liège à partir de sources autorisées : OpenStreetMap (ODbL, attribution), sites et réseaux officiels des établissements, presse et guides locaux cités comme sources, **jamais en copiant le contenu Google**. Pour chaque lieu : nom, adresse, coordonnées (OSM ou géocodage sur nos propres données), site, spécialités observables, sources et date.
2. Liste présentée à Quentin (en modal ou en tableau) : environ 25 à 40 candidats, Quentin coche ce qui entre dans la sélection.
3. Fiches publiées en statut « publié » uniquement après validation. Photos : celles des sites et réseaux officiels du café, créditées, avec la mention de retrait (voir Décisions). Sans photo disponible, la fiche affiche un visuel de marque (tampon W). Jamais de photo générée présentée comme réelle.
4. Guide « Les meilleurs cafés de Liège » avec méthode de sélection explicite, auteur et date.

## Identité

Logo 6C et monogramme W extraits des data URI du brief (raster). Vectorisation fidèle à vérifier visuellement, sans réinterprétation. Palette : vert forêt `#143D25`, crème `#F5E9D4`, orange brûlé `#D45C1B` (CTA ponctuels), espresso `#25251D`. Titres en serif douce expressive, UI en sans-serif lisible, polices sous licence libre (choix et licence notés par le builder). Mobile-first : barre d'onglets basse (Explorer, Carte, Passeport, Profil), cibles tactiles ≥ 44 px, contraste AA.

## SEO / GEO

Section « SEO & GEO » du brief, appliquée telle quelle : SSR, canonical, sitemap des pages publiées uniquement, robots.txt, pages privées en noindex, facettes non indexées, JSON-LD WebSite, BreadcrumbList, Article et CafeOrCoffeeShop avec **nos** données visibles uniquement (aucune donnée Google, aucun aggregateRating), Open Graph par page. Search Console + Bing Webmaster configurés sur le domaine à la mise en ligne.

## Infra à mettre en place (par Claude)

- Installer `gcloud`, connexion de Quentin (navigateur). Créer le projet `wheres-coffee` (ou le nom libre le plus proche). Activer Maps JavaScript API, Places UI Kit et Places API (New). Créer les clés restreintes et le client OAuth (écran de consentement en mode externe, domaine `wheres.coffee`). **Arrêt : association d'un compte de facturation, que Quentin valide.**
- `wrangler login` (Quentin, navigateur). Créer le Worker, les bases D1 dev/prod, le bucket R2 et les secrets. Ajouter la zone `wheres.coffee` sur Cloudflare (offre gratuite), puis basculer les serveurs DNS chez OVH vers Cloudflare via l'API OVH. Configurer domaine custom, HTTPS, `www` → apex.
- Dépôt git local `~/Projects/wheres-coffee`, et dépôt GitHub privé si `gh` est connecté.

## Tests attendus

Ceux listés au point 8 et en méthode D du brief : parcours, permissions (double revendication, refus, révocation, édition d'un autre café), collection et progression (visites répétées, ville complétée, changement de sélection), horaires exceptionnels, source contradictoire, Google introuvable ou désactivé, coût, accessibilité, liens et SEO. Intégrations Google simulées en test.

## Laissé au builder

Choix précis des polices, de la librairie de composants (aucune imposée) et du fournisseur de tuiles OSM. Découpage des migrations, rayon de confirmation de visite (~150 m proposé), seuils de quotas Google (proposition : très bas au départ, par exemple 200 rapprochements/jour et un budget de 10 €/mois avec alertes à 50/90/100 %).
