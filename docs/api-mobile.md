# Contrat de données des apps natives

Les apps iOS et Android lisent ces routes JSON. Elles sont publiques : aucune session, aucun cookie, aucune donnée de membre. Le site et les apps partagent le même service et les mêmes données.

Décision du 27/12/2026 (`docs/DECISIONS.md`, issue 219) : la cible est un parcours natif Explorer, fiche café et retour. Aujourd'hui l'app charge encore tout depuis le site, et les écrans non migrés continueront de l'être.

## Routes

| Route | Contenu | Cache |
|---|---|---|
| `GET /api/cafes.json` | Liste des cafés listés, avec horaires et jours particuliers. Paramètres : `city`, `tags`, `q`, `near`. | 5 minutes, jamais avec `near` |
| `GET /api/cafes/{citySlug}/{cafeSlug}.json` | Détail d'un café | 5 minutes |

Le détail répond `404` avec `{ "error": "not_found" }` pour un café inconnu, une ville non publiée, un statut non visible ou un paramètre mal formé. Un café fermé pour de bon répond encore, comme sa fiche web.

Tout statut autre que 200, ou une réponse qui n'est pas du JSON (le site sert une page HTML en 503 quand la base ne répond pas), veut dire panne.

## Détail d'un café

```json
{
  "v": 1,
  "generatedAt": "2026-12-29T09:00:00.000Z",
  "timezone": "Europe/Brussels",
  "cafe": {
    "id": "01EXEMPLE0000000000000000",
    "slug": "kawa-hors-chateau",
    "name": "Kawa (rue Hors-Château)",
    "shortName": "Kawa",
    "branch": "rue Hors-Château",
    "address": "Rue Hors-Château 5",
    "postalCode": "4000",
    "cityName": "Liège",
    "citySlug": "liege",
    "countrySlug": "belgique",
    "quartier": "Hors-Château",
    "lat": 50.6466,
    "lon": 5.5786,
    "status": "published",
    "toConfirm": false,
    "tags": [{ "tag": "specialty", "label": "Café de spécialité" }, { "tag": "terrasse", "label": "Terrasse" }],
    "specialties": ["café de spécialité", "cookies"],
    "description": "Un comptoir étroit, un filtre du jour et des cookies maison.",
    "priceNote": "Espresso à 2,80 €",
    "photos": [{ "url": "/media/cafes/01EXEMPLE/1.webp?v=tpcao0", "thumb": "/media/cafes/01EXEMPLE/1.w320.webp?v=tpcao0", "large": "/media/cafes/01EXEMPLE/1.w1080.webp?v=tpcao0", "author": "Kawa Liège", "platform": "instagram" }],
    "sticker": null,
    "hours": [{ "weekday": 1, "opens": "08:30", "closes": "18:00" }, { "weekday": 2, "opens": "08:30", "closes": "18:00" }],
    "hoursVerifiedAt": "2026-12-20T09:00:00.000Z",
    "exceptions": [{ "date": "2026-12-31", "closed": false, "opens": "09:00", "closes": "15:00", "note": "Réveillon" }],
    "open": { "state": "open", "lead": "Ouvert", "rest": "jusqu’à 18 h" },
    "menu": { "priced": true, "delivery": false, "sections": [{ "name": "Cafés", "detail": "toute la journée", "items": [{ "name": "Espresso", "price": 2.8, "note": "origine du mois" }, { "name": "Filtre du jour", "price": null, "note": null }] }] },
    "links": { "website": "https://kawa.example", "instagram": "https://www.instagram.com/kawa.example/", "facebook": null, "phone": "+3242230232" },
    "url": "https://wheres.coffee/fr/belgique/liege/kawa-hors-chateau/"
  }
}

```

| Champ | Règle |
|---|---|
| `v` | Version du contrat. Aujourd'hui `1`. |
| `generatedAt` | Heure du calcul, en UTC. `open` vaut pour cet instant. |
| `timezone` | Fuseau des horaires. Toutes les heures de `hours` et `exceptions` sont locales à ce fuseau. |
| `name`, `shortName`, `branch` | Nom complet, titre sans l'antenne, antenne entre parenthèses ou `null`. |
| `status` | `published`, `temp_closed` ou `closed`. |
| `toConfirm` | Fiche sans date de vérification : informations à confirmer. |
| `tags` | Attributs, avec le libellé de la pastille de la fiche (« Chiens admis »). |
| `specialties` | Ce qui se boit ou se mange, comme « On y trouve ». |
| `description` | Le mot de la rédaction, ou `null`. |
| `photos` | Chemins relatifs à l'origine du site. `thumb` fait 320 px de large, `large` 1080 px. Liste vide sans photo. |
| `sticker` | Sticker d'un café partenaire, en PNG, sinon `null`. |
| `hours` | `weekday` : 0 pour lundi, 6 pour dimanche. Heures en `HH:MM`. Une fermeture avant l'ouverture veut dire après minuit. |
| `hoursVerifiedAt` | Vérification la plus ancienne de la semaine, ou `null` sans horaires. |
| `exceptions` | Jours particuliers validés, à partir d'aujourd'hui. `closed` vrai : fermé ce jour. `opens` et `closes` à `null` : heures non précisées. |
| `open` | La ligne de disponibilité de la fiche web, mot pour mot. Voir plus bas. |
| `menu` | Carte relevée, ou `null`. `priced` faux : aucun prix connu, le titre est « Au menu » et pas « Les prix ». `delivery` vrai : ce sont des prix en livraison, à dire. `price` en euros, ou `null`. `note` : précision d'un article, ou `null`. |
| `links` | Site, Instagram, Facebook, téléphone. Valeurs brutes, sans mise en forme. Chaque valeur peut être `null`. |
| `url` | Adresse canonique de la fiche web, absolue. Sert au partage. |

### `open`

Le serveur fait le calcul avec la règle du site (`src/lib/open-status.ts`) : fuseau de Bruxelles, jours particuliers, jours fériés.

| `state` | `lead` | `rest` |
|---|---|---|
| `open` | Ouvert | « jusqu’à 18 h », ou « Ferme dans 12 min » dans la dernière demi-heure |
| `closed` | Fermé | « Rouvre à 14 h », « Rouvre demain à 8 h 30 », « Rouvre lundi », ou `null` |
| `unsure` | Horaires à confirmer | `null` |
| `temp_closed` | Temporairement fermé | une phrase de conseil |
| `closed_for_good` | Définitivement fermé | une phrase d'explication |

`unsure` : pas d'horaires, jour férié sans annonce du café, ou annonce sans heures. Dans ce cas l'app ne dit ni ouvert ni fermé.

Les heures affichées contiennent des espaces insécables. L'app affiche `lead` et `rest` tels quels.

L'app affiche `open` tel quel. Elle ne refait pas ce calcul avec `hours` et `exceptions` du détail : un jour férié sans annonce, le serveur dit `unsure` et un calcul local dirait « Ouvert ». Elle recharge le détail quand `generatedAt` a plus de 2 minutes. Le calcul local ne vaut que pour la liste `/api/cafes.json`, où le serveur ajoute déjà les jours fériés incertains (`appTimes`). Hors ligne ou après une panne, l'app montre « Horaires à confirmer » plutôt qu'un état périmé.

## Ce que le contrat ne donne jamais

Données de membre, sources internes d'un relevé, identifiant Google, règles des stickers secrets, auteur d'une proposition. Le test `tests/unit/cafe-contract.test.ts` le vérifie.

## Compatibilité

- On ajoute des champs. Une app ignore un champ qu'elle ne connaît pas.
- On ne retire pas un champ, on ne le renomme pas et on ne change pas son type sans passer à `v: 2`.
- Un nouvel état de `open.state` est un changement de version.
- `tests/unit/cafe-contract.test.ts` fige la forme. Il échoue si un champ disparaît ou change de type.

## Code

| Fichier | Rôle |
|---|---|
| `src/domain/cafe-contract.ts` | Fabrique la réponse. Fonction pure. |
| `src/pages/api/cafes/[city]/[cafe].json.ts` | Lit la base et appelle la fonction. |
| `src/pages/api/cafes.json.ts` | Liste. |

## Valeurs de design partagées

`design/tokens.json` porte les couleurs de marque, les rôles, les tailles du kit, les espacements et les tailles de texte de base. `node scripts/design-tokens.mjs` génère `mobile/ios/App/Shared/DesignTokens.swift` et `mobile/android/app/src/main/java/coffee/wheres/app/ui/DesignTokens.kt`. Ces deux fichiers ne se modifient pas à la main.

Le web garde `src/styles/tokens.css`. `tests/unit/design-tokens.test.ts` échoue si une valeur du JSON s'écarte du CSS ou si un fichier généré n'est pas à jour. Pour changer une valeur : la changer dans le CSS et dans le JSON, puis relancer le script.

## Actions d'un membre depuis une fiche native

Ces routes existent pour le site et servent aussi aux apps, avec la session du site (relais par la WebView tant que la session native n'existe pas). Réponses privées, jamais en cache.

- `GET /api/likes/?ids=a,b` → `{ counts, liked }` ; `POST /api/likes/` (`cafeId`) → `{ liked, count }`.
- `GET /api/favorites/?ids=a,b` → `{ signedIn, favorites }` : l'état « À visiter » du membre courant ; sans session, `signedIn` est faux et la liste est vide.
- `POST /api/favorites/` (`cafeId`, en-tête `Accept: application/json`) → `{ favorite }`. Sans session : redirection vers la connexion.
- `GET /api/visits/?cafeId=<id>` → `{ signedIn, today, visits }` : le passage du jour du membre dans ce café (`today` : `{ id, confirmation, confirmedAt }` ou `null`, un souvenir ne compte pas) et son nombre de passages. Sert à dire « Tamponné » et à vérifier un tampon dont la réponse s'est perdue, avant de proposer un nouvel envoi.
- `POST /api/visits/` : le tampon. Voir `src/pages/api/visits.ts` ; une seule visite par café et par jour, le serveur décide seul si elle est confirmée.

## Pages du site embarquées dans l'app V3

Une page encore web est un écran de la pile native. L'app fournit la barre du haut, le retour, la barre du bas et le grain. Elle pose, dans un script au début du document (`WKUserScript`, `.atDocumentStart`), avant tout rendu :

```js
document.documentElement.dataset.shell = 'native';
document.documentElement.style.setProperty('--shell-bottom', '83px');
```

L'attribut ne compte qu'avec l'User-Agent de l'app (`data-app`). Sans lui, rien ne change : ni dans un navigateur, ni dans l'app actuelle.

| Sujet | Contrat |
|---|---|
| `--shell-bottom` | Tout ce que la barre native couvre en bas de la webview, zone sûre comprise. Par défaut : 72 px plus la zone sûre. Si la webview a déjà la barre dans sa zone sûre, l'app pose `env(safe-area-inset-bottom)`. L'app peut changer la valeur à tout moment (barre repliée, clavier). |
| Haut de page | Le site dégage `env(safe-area-inset-top)`. Une webview posée sous la barre du haut n'a rien à dire ; une webview qui passe derrière reçoit sa hauteur d'iOS, dans la zone sûre. |
| Titre | La barre native affiche `document.title` sans la fin « ` · Where's Coffee?` ». Quand le `h1` dit la même chose, il reste dans la page pour VoiceOver mais ne s'affiche plus. Quand il dit autre chose (`@pseudo` sur Moi, phrase d'accueil), il reste visible. |
| Retour | Les liens « ← » du corps et « Fermer » de l'année sont masqués. « Retour » entre deux étapes d'une proposition reste : il ne quitte pas la page. |
| Liens | L'app intercepte un lien dont le chemin (`pathname`) change et pousse un écran. Même chemin, autre `?` ou `#` : elle laisse faire le site (vues, filtres, ancres). Un formulaire reste au site, redirection comprise. |
| Transitions | Le site anime une vue de la même page et la suite d'un formulaire. Un écran ouvert ou refermé par l'app à travers le routeur (`appUrlOpen`, `history.back()`) arrive sans animation. Le geste `wc:swipe` est ignoré : c'est celui d'iOS. |
| Feuilles du site | Elles montent au-dessus de la page et gardent leurs commandes au-dessus de la barre native. `document.querySelector('[data-stamp]').click()` ouvre toujours « Où es-tu ? ». |

Code : `src/styles/app.css` (« Page embarquée »), `src/layouts/Base.astro` (titre), `src/scripts/router.ts` (`embedded`). Tests : `tests/e2e/app-mode.spec.ts`, « page embarquée ». Pour tout nouvel élément collé en bas de l'écran, partir de `var(--safe-bottom)`, jamais de `env(safe-area-inset-bottom)`.
