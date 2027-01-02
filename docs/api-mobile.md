# Contrat de données des apps natives

Les apps iOS et Android lisent ces routes JSON. Celles du guide sont publiques : aucune session, aucun cookie, rien qu'un invité ne voie déjà sur le site. Celles d'un membre sont à part, plus bas. Le site et les apps partagent le même service et les mêmes données.

Décision du 27/12/2026 (`docs/DECISIONS.md`, issue 219) : la cible est un parcours natif Explorer, fiche café et retour. Aujourd'hui l'app charge encore tout depuis le site, et les écrans non migrés continueront de l'être.

## Routes

| Route | Contenu | Cache |
|---|---|---|
| `GET /api/villes.json` | Villes que l'on peut choisir. | 5 minutes |
| `GET /api/accueil/{ville}.json` | Accueil d'un invité dans une ville : couvertures du jour, sélection, quartier. | 5 minutes au plus, jamais au-delà de `until` |
| `GET /api/me/accueil/?ville=` | Accueil d'un membre dans une ville. `escale` : ville choisie pour la première fois. | jamais |
| `GET /api/cafes.json` | Liste des cafés listés, avec horaires et jours particuliers. Paramètres : `city`, `tags`, `q`, `near`. | 5 minutes, jamais avec `near` |
| `GET /api/cafes/{citySlug}/{cafeSlug}.json` | Détail d'un café | 5 minutes |

Le détail répond `404` avec `{ "error": "not_found" }` pour un café inconnu, une ville non publiée, un statut non visible ou un paramètre mal formé. Un café fermé pour de bon répond encore, comme sa fiche web.

Tout statut autre que 200, ou une réponse qui n'est pas du JSON (le site sert une page HTML en 503 quand la base ne répond pas), veut dire panne.

## Liste des cafés

`{ "v": 1, "cafes": [ … ] }`. Un café porte `id`, `slug`, `name`, `address`, `postalCode`, `cityName`, `citySlug`, `countrySlug`, `timezone`, `quartier`, `lat`, `lon`, `status`, `toConfirm`, `specialties`, `hours` et `exceptions`, comme dans le détail, avec ces différences :

| Champ | Règle |
|---|---|
| `tags` | Les codes seuls (`terrasse`), sans libellé. |
| `badges` | Les distinctions du guide, par priorité : `new`, `institution`, `popular`. Une carte ne montre que la première. Liste vide le plus souvent. Dans le détail : `distinctions`, avec leur libellé. |
| `photo` | La première photo, ou `null` : `url`, `thumb` (320 px de large), `author`, `platform`, `focal`. Ni `alt`, ni dimensions : l'app retient le format d'une photo quand elle l'a décodée. `focal` : comme dans le détail. |
| `exceptions` | `unconfirmed` vrai : jour férié du pays du café, sans annonce de sa part, à dire « à confirmer ». |
| `timezone` | Fuseau de sa ville (`Europe/Brussels`, `America/New_York`). `hours`, `exceptions`, « aujourd'hui » et « demain » se lisent à cette heure-là, jamais à celle du téléphone. Absent (liste gardée d'avant ce champ) : `Europe/Brussels`. |
| `distance_m` | Seulement avec `near`. |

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
    "timezone": "Europe/Brussels",
    "quartier": "Hors-Château",
    "lat": 50.6466,
    "lon": 5.5786,
    "status": "published",
    "toConfirm": false,
    "tags": [{ "tag": "specialty", "label": "Café de spécialité" }, { "tag": "terrasse", "label": "Terrasse" }],
    "specialties": ["café de spécialité", "cookies"],
    "description": "Un comptoir étroit, un filtre du jour et des cookies maison.",
    "priceNote": "Espresso à 2,80 €",
    "photos": [{ "url": "/media/cafes/01EXEMPLE/1.webp?v=tpcao0", "thumb": "/media/cafes/01EXEMPLE/1.w320.webp?v=tpcao0", "large": "/media/cafes/01EXEMPLE/1.w1080.webp?v=tpcao0", "author": "Kawa Liège", "platform": "instagram", "alt": "Le comptoir de Kawa", "focal": { "x": 0.5, "y": 0.2 } }],
    "sticker": null,
    "distinctions": [{ "kind": "new", "label": "Nouveau !" }],
    "addresses": [],
    "hours": [{ "weekday": 1, "opens": "08:30", "closes": "18:00" }, { "weekday": 2, "opens": "08:30", "closes": "18:00" }],
    "hoursVerifiedAt": "2026-12-20T09:00:00.000Z",
    "hoursSource": { "url": "https://kawa.example/horaires" },
    "exceptions": [{ "date": "2026-12-31", "closed": false, "opens": "09:00", "closes": "15:00", "note": "Réveillon", "source": "https://www.instagram.com/p/exemple/" }],
    "open": { "state": "open", "lead": "Ouvert", "rest": "jusqu’à 18 h" },
    "menu": { "priced": true, "delivery": false, "sections": [{ "name": "Cafés", "detail": "toute la journée", "items": [{ "name": "Espresso", "price": 2.8, "note": "origine du mois" }, { "name": "Filtre du jour", "price": null, "note": null }] }] },
    "links": { "website": "https://kawa.example", "instagram": "https://www.instagram.com/kawa.example/", "facebook": null, "phone": "+3242230232" },
    "regulars": { "crown": { "handle": "lea-cafe", "url": "https://wheres.coffee/fr/membres/lea-cafe/", "days": 9 }, "rows": [{ "rank": 1, "handle": "lea-cafe", "url": "https://wheres.coffee/fr/membres/lea-cafe/", "days": 9 }, { "rank": 2, "handle": "noe", "url": null, "days": 3 }] },
    "reviews": {
      "liked": [{ "tag": "filtre", "label": "Bon filtre", "count": 4 }],
      "items": [{ "id": "01AVIS", "author": "lea-cafe", "url": "https://wheres.coffee/fr/membres/lea-cafe/", "body": "Un filtre net, un accueil simple.", "createdAt": "2026-12-12T10:00:00.000Z", "tags": [{ "tag": "filtre", "label": "Bon filtre" }], "reply": "Merci Léa !" }]
    },
    "nearby": [{ "id": "01VOISIN", "slug": "grain-liege", "name": "Grain", "citySlug": "liege", "countrySlug": "belgique", "meters": 240 }],
    "sameSpirit": [{ "id": "01ESPRIT", "slug": "mapa", "name": "Mapa", "citySlug": "liege", "countrySlug": "belgique", "common": "Terrasse" }],
    "url": "https://wheres.coffee/fr/belgique/liege/kawa-hors-chateau/"
  }
}

```

| Champ | Règle |
|---|---|
| `v` | Version du contrat. Aujourd'hui `1`. |
| `generatedAt` | Heure du calcul, en UTC. `open` vaut pour cet instant. |
| `timezone` | Fuseau de la ville du café, à la racine et dans `cafe` (la même valeur, comme dans la liste). Toutes les heures de `hours` et `exceptions` sont locales à ce fuseau. |
| `name`, `shortName`, `branch` | Nom complet, titre sans l'antenne, antenne entre parenthèses ou `null`. |
| `status` | `published`, `temp_closed` ou `closed`. |
| `toConfirm` | Fiche sans date de vérification : informations à confirmer. |
| `tags` | Attributs, avec le libellé de la pastille de la fiche (« Chiens admis »). |
| `specialties` | Ce qui se boit ou se mange, comme « On y trouve ». |
| `description` | Le mot de la rédaction, ou `null`. |
| `photos` | Chemins relatifs à l'origine du site. `thumb` fait 320 px de large, `large` 1080 px. `alt` : la description pour VoiceOver. `focal` : le point important de la photo, `{ "x", "y" }` de 0 à 1 depuis son coin haut gauche, posé à la main par le guide (`photo cadrer`), ou `null` s'il n'y en a pas (le cas de presque toutes). Un cadre qui coupe la photo garde ce point dedans, comme `object-position: x% y%` sur le site ; sans lui, l'app choisit seule. Liste vide sans photo. |
| `sticker` | Sticker d'un café partenaire, en PNG, sinon `null`. |
| `distinctions` | Distinctions du guide, dans l'ordre de la fiche : `new`, `institution`, `popular`. Souvent vide. |
| `addresses` | Toutes les adresses de la même maison, celle-ci comprise (`current`), ou vide si elle est seule. `label` et `detail` : les deux lignes de la carte d'adresse. Chaque adresse reste un café distinct, avec ses propres visites. |
| `hours` | `weekday` : 0 pour lundi, 6 pour dimanche. Heures en `HH:MM`. Une fermeture avant l'ouverture veut dire après minuit. |
| `hoursVerifiedAt` | Vérification la plus ancienne de la semaine, ou `null` sans horaires. |
| `exceptions` | Jours particuliers validés, à partir d'aujourd'hui dans la ville du café. `closed` vrai : fermé ce jour. `opens` et `closes` à `null` : heures non précisées. |
| `hoursSource` | Page publique où les horaires ont été relevés, ou `null` (donnés par le gérant, ou sans source en ligne). `exceptions[].source` : pareil pour l'annonce d'un jour particulier. |
| `regulars` | « Les habitués » vus par un invité : cinq lignes au plus, seulement les membres qui ont choisi d'apparaître. `crown` : la Couronne du comptoir, ou `null` (elle est à prendre). `days` : jours de visite confirmée. `url` : `null` si le profil n'est pas public. |
| `reviews` | Avis publiés, vingt au plus, du plus récent au plus ancien. `author` vaut « Membre » si le profil n'est pas public. `liked` : « Ce que les membres ont aimé ». `reply` : la réponse du café, ou `null`. Un membre peut avoir bloqué un auteur : l'app connectée ne montre que les `id` présents dans `GET /api/reviews/?cafeId=`. Si cette lecture échoue, elle ne montre aucun avis et propose de réessayer : jamais ceux d'un auteur peut-être bloqué. |
| `nearby`, `sameSpirit` | « Autour de ce café » (`meters` à vol d'oiseau) et « Dans le même esprit » (`common` : l'envie partagée). Photo et horaires : dans `/api/cafes.json`, par `id`. |
| `open` | La ligne de disponibilité de la fiche web, mot pour mot. Voir plus bas. |
| `menu` | Carte relevée, ou `null`. `priced` faux : aucun prix connu, le titre est « Au menu » et pas « Les prix ». `delivery` vrai : ce sont des prix en livraison, à dire. `price` en euros, ou `null`. `note` : précision d'un article, ou `null`. |
| `links` | Site, Instagram, Facebook, téléphone. Valeurs brutes, sans mise en forme. Chaque valeur peut être `null`. |
| `url` | Adresse canonique de la fiche web, absolue. Sert au partage. |

### `open`

Le serveur fait le calcul avec la règle du site (`src/lib/open-status.ts`) : fuseau de la ville du café, jours particuliers, jours fériés de son pays.

| `state` | `lead` | `rest` |
|---|---|---|
| `open` | Ouvert | « jusqu’à 18h », ou « Ferme dans 12 min » dans la dernière demi-heure |
| `closed` | Fermé | « Rouvre à 14h », « Rouvre demain à 8h30 », « Rouvre lundi », ou `null` |
| `unsure` | Horaires à confirmer | `null` |
| `temp_closed` | Temporairement fermé | une phrase de conseil |
| `closed_for_good` | Définitivement fermé | une phrase d'explication |

`unsure` : pas d'horaires, jour férié sans annonce du café, ou annonce sans heures. Dans ce cas l'app ne dit ni ouvert ni fermé.

Les heures affichées contiennent des espaces insécables. L'app affiche `lead` et `rest` tels quels.

L'app montre partout le même calcul : celui de la liste `/api/cafes.json` (`Cafe.status(at:)`), où le serveur ajoute déjà les jours fériés incertains (`appTimes`). Accueil et la fiche le lisent au même instant, sinon l'un dirait « Ouvert » et l'autre « Fermé ». `open` sert quand le café n'est pas dans la liste, par exemple une fiche reçue par lien avant son chargement. Ne pas recalculer avec `hours` et `exceptions` du détail : un jour férié sans annonce, le serveur dit `unsure` et ce calcul-là dirait « Ouvert ». Hors ligne, la fiche garde l'état calculé et ajoute la date des horaires enregistrés ; « Horaires à confirmer » reste réservé aux horaires vraiment incertains, ou à une fiche hors ligne absente de la liste.

## Ce que le contrat ne donne jamais

Donnée d'un membre qu'un invité ne voit pas sur la fiche web (e-mail, identifiant, profil privé, visites), sources internes d'un relevé, identifiant Google, règles des stickers secrets, auteur d'une proposition. Le test `tests/unit/cafe-contract.test.ts` le vérifie.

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
- `POST /api/visits/` : le tampon. Voir `src/pages/api/visits.ts` ; la réponse porte aussi `stickers`, les gains de ce geste nommés et dessinés comme au Passeport, sans les secrets ; une seule visite par café et par jour, le serveur décide seul si elle est confirmée. `visitedOn` est le jour civil de la ville du café ; vide, le serveur prend celui d'aujourd'hui là-bas. Mieux vaut le laisser vide que l'envoyer au jour du téléphone.

## Écrans d'un membre

Lectures privées pour les écrans natifs, avec la session du site. 200 et `private, no-store`, sauf mention contraire. Sans session : `{ "signedIn": false }` et rien d'autre, sauf la Boutique, dont le catalogue se lit sans compte. Aucune de ces lectures n'attribue ni ne marque quoi que ce soit comme vu ; seule l'action `POST /api/me/stickers/` attribue, à la demande.

Une panne ne veut jamais dire « déconnecté » : si la session ne peut pas être lue, ces routes, `GET /api/favorites/`, `GET /api/visits/` et `GET /api/reviews/` répondent 503 (`{ "error": "indisponible" }`). L'app garde ce qu'elle montrait et réessaie. Seul un 200 avec `signedIn` faux veut dire déconnecté.

Deux écritures communes au site ont lieu avant la route, dans `src/middleware.ts` :
- **Session prolongée** : une session de plus d'un jour est prolongée de 30 jours, et la réponse porte un `Set-Cookie`. L'app doit le garder (même magasin de cookies que la webview), sinon le membre est déconnecté à l'ancienne échéance.
- **Jour d'activité** : la première lecture de `/api/me/` de la journée le note, comme l'ouverture d'une page, avec un cookie `wc_day`. Un sticker peut être attribué à ce moment-là, avec `seen` faux.

| Route | Contenu | Requêtes en base (invité, membre) |
|---|---|---|
| `GET /api/me/` | Moi : nom affiché, initiale, avatar, solde, droits, compteurs | 0, 16 (une de plus pour l'administrateur) |
| `GET /api/me/passport/` | Passeport : villes, passages récents, stickers, objectifs, série, quête | 0, 17 |
| `GET /api/me/shop/` | Boutique : solde, mes bons, stickers en vente, offres | 1, 4 |
| `GET /api/me/bons/?cafeId=` | « Présenter mon bon » : un bon utilisable à cette adresse, ou `null` | 0, 1 |
| `GET /api/me/bons/{id}/` | Un seul bon à présenter, avec son code | 0, 1 |
| `GET /api/me/favorites/` | À visiter, puis déjà visités | 0, 2 |
| `GET /api/me/journal/` | Mon journal, filtré ou pour un seul café, avec mes notes et mes photos | 0, 3 (2 avec `apres`) |
| `GET /api/me/year/` | Mon année en cafés | 0, 3 (jusqu'à 14 si un sticker date de l'année) |
| `GET /api/me/month/?m=` | Mes petites manies d'un mois | 0, 1 |
| `POST /api/me/stickers/` | Attribue les stickers mérités en attente | |
| `GET /api/me/secrets/{id}.png` | L'image d'un sticker secret que j'ai | 0, 1 |
| `GET /api/me/crowns/` | Mes couronnes, même avec un profil privé | 0, 3 (4 si une couronne est chez un café partenaire) |
| `GET /api/me/woffees/` | Mon relevé de woffees | 0, 10 |
| `GET /api/me/friends/` | Mes amis | 0, 5 |
| `GET /api/me/contributions/` | Mes contributions | 0, 1 |
| `GET /api/me/settings/` | Mes réglages | 0, 2 |
| `GET /api/me/document/` | Mon document : couverture et feuillet d'identité | 0, 12 |

S'y ajoute la lecture de la session, commune à toutes les routes. Le détail public d'un café (`/api/cafes/{ville}/{café}.json`) en fait 14. `/api/me/bons/` sans `cafeId` : 400.

### Moi

```json
{ "signedIn": true, "name": "@lea-cafe", "initial": "L", "headerInitial": "L", "image": null, "woffees": 370, "profileUrl": "/fr/membres/lea-cafe/", "manager": false, "admin": false,
  "counts": { "passages": 36, "cafes": 12, "stickers": 9, "toVisit": 4, "friendRequests": 1, "gestion": 0 } }
```

`headerInitial` : l'initiale de l'en-tête, comme sur le site. `null` sans nom public : l'en-tête montre la casquette. `initial` retombe, elle, sur le pseudo ou l'adresse.

`profileUrl` : `null` si le profil est privé. `manager` et `admin` disent quoi montrer ; chaque page vérifie elle-même les droits. `counts.stickers` ne compte pas les stickers secrets, comme la page Moi.

### Mes couronnes

```json
{ "signedIn": true, "listed": true, "hasHandle": true, "crowns": [{ "name": "Kawa", "address": "Rue 1", "cityName": "Liège", "url": "/fr/belgique/liege/kawa/", "art": null }] }
```

Même forme que `crowns` sur la page publique d'un membre. `listed` : faux sans pseudo, ou sans profil public ni participation au classement ; on ne peut alors pas en porter. `hasHandle` : faux sans pseudo, la première chose à régler.

### Passeport

```json
{ "signedIn": true, "woffees": 370, "counts": { "cafes": 12, "cities": 1, "stickers": 10 }, "pending": false, "activeCity": "liege",
  "cities": [{ "slug": "liege", "name": "Liège", "countrySlug": "belgique", "cafes": 12, "discovered": true, "complete": false, "progress": { "current": 12, "target": 37, "hint": "Encore 25 cafés à découvrir." }, "firstDay": "2026-10-17", "stamp": "/brand/city-stamps/png/liege.png" }],
  "recent": [{ "id": "01VISITE", "day": "2026-12-26", "status": "confirmed", "drink": "Flat white", "cafe": { "id": "01EXEMPLE", "slug": "kawa", "name": "Kawa", "citySlug": "liege", "cityName": "Liège", "countrySlug": "belgique" } }],
  "stickers": [{ "id": "bronze:liege", "name": "Liège · Bronze", "description": "5 cafés de Liège.", "family": "ville", "art": "/brand/stickers/png/02-bronze-5.png", "seen": true, "awardedOn": "2026-11-02" }],
  "goals": [{ "id": "or:liege", "name": "Liège · Or", "description": "19 cafés de Liège.", "family": "ville", "art": "/brand/stickers/png/04-half-city.png", "current": 12, "target": 19, "href": "/fr/belgique/liege/?nonvisites=1#toutes" }],
  "next": { "id": "or:liege", "text": "Plus que 7 cafés à Liège pour décrocher le sticker Or !" },
  "streak": { "weeks": 3, "best": 5, "joker": false, "thisWeek": true },
  "quest": { "label": "Retourne dans un café de ton passeport.", "href": "/fr/passport/journal/?vue=cafes", "cta": "Voir mes cafés", "done": false, "woffees": 20 } }
```

- `day` suit la précision du souvenir : `2026-12-26`, `2026-12`, ou `null` sans date. `status` : `confirmed`, `declared` ou `souvenir`.
- `pending` : un sticker est mérité mais pas encore attribué. La lecture ne l'attribue pas ; le passeport du site le fait à son ouverture, un tampon aussi. L'app envoie alors `POST /api/me/stickers/` (plus bas).
- `stamp` : le timbre de la ville en PNG (800 px sur le grand côté), ou `null` sans dessin.
- `art` : PNG, ou `null` quand le site dessine un repli. Un sticker secret (`family` : `secret`) n'est là qu'une fois obtenu, avec une image à lui (`/api/me/secrets/{id}.png`, même session, gardée un jour par l'appareil : `private, max-age=86400` ; un refus, lui, ne se garde pas). `seen` faux : il n'a pas encore été révélé ; l'app joue la révélation avant de l'afficher dans la collection, puis envoie `POST /api/scc/reveal/`, qui les marque tous comme vus. `seen` est toujours vrai pour les autres stickers. Rien ne dit combien il en reste ni lesquels.

### Boutique

```json
{ "signedIn": true, "woffees": 370,
  "bons": [{ "id": "01BON", "offerId": "01OFFRE", "title": "Un filtre offert", "state": "active", "counter": false, "lastDay": "2027-01-24", "usedOn": null, "cafe": { "id": "01EXEMPLE", "slug": "kawa", "name": "Kawa", "address": "Rue Hors-Château 5", "citySlug": "liege" }, "url": "/fr/passport/portefeuille/#bon-01BON" }],
  "sections": [{ "id": "serie", "title": "Série du mois", "intro": "…", "items": [{ "id": "premium-doppio", "name": "Doppio", "line": "J’avais dit un seul café. Pas un seul shot.", "price": 150, "art": "/brand/stickers/png/premium/premium-doppio.png", "requires": "Solo", "state": "available", "missing": 0 }] }],
  "offers": [{ "id": "01OFFRE", "title": "Un filtre offert", "description": null, "price": 130, "stock": 12, "lastDay": null, "validityDays": 30, "cooldownDays": 30, "once": false, "state": "held", "missing": 0, "againOn": null, "bons": ["01BON"], "sticker": null, "cafe": { "id": "01EXEMPLE", "slug": "kawa", "name": "Kawa", "address": "Rue Hors-Château 5", "citySlug": "liege" } }] }
```

- `bons` : à utiliser d'abord, puis utilisés et expirés. Jamais de code : il se lit sur le bon, à `url` ou par `GET /api/me/bons/{id}/`. `counter` : code comptoir, que le membre déclare utilisé lui-même. `lastDay` : dernier jour compris.
- **Bon à présenter**, `GET /api/me/bons/{id}/` : `{ "signedIn": true, "bon": { …un bon comme ci-dessus, "description": null, "gotOn": "2026-12-26", "code": "BBBB-2222" } }`. `code` est `null` dès que le bon est utilisé ou expiré ; `bon` est `null` s'il n'existe pas ou appartient à un autre membre. L'app demande le code à l'ouverture du bon, ne l'enregistre pas sur l'appareil, ne l'écrit pas dans ses journaux et l'oublie quand l'écran se ferme ou que le membre se déconnecte.
- `rules` et `rulesNote` : « Gagner des woffees », `[{ "woffees": 30, "label": "Première visite confirmée sur place d’un café" }]`, aussi pour un invité. L'app n'écrit aucun montant elle-même.
- `firstStamp` : ce que rapporte un tout premier tampon confirmé sur place, `{ "woffees": 130, "line": "Ton premier tampon confirmé sur place rapporte 130 woffees, les points de la maison." }`, aussi pour un invité. `line` est la phrase de « Comment ça marche » du site, à montrer telle quelle. L'Accueil de l'app ne l'affiche plus : « Ton premier tampon » reprend le texte du site. Absent d'une ancienne réponse : l'app n'affiche rien.
- État d'un sticker : `owned`, `locked` (obtenir `requires` d'abord), `guest`, `missing` (il manque `missing` woffees), `available`.
- État d'une offre : `held` (un bon à utiliser d'abord), `once_done`, `later` (dès `againOn`), `sold_out`, `missing`, `guest`, `available`. Le serveur garde le dernier mot à l'échange.

### Bon d'un café, À visiter, journal

```json
{ "signedIn": true, "count": 1, "bon": { "id": "01BON", "state": "active", "…": "comme dans la Boutique" } }
```
```json
{ "signedIn": true, "toVisit": [{ "id": "01EXEMPLE", "slug": "kawa", "name": "Kawa", "citySlug": "liege", "cityName": "Liège", "countrySlug": "belgique", "address": "Rue Hors-Château 5", "cafeStatus": "published", "status": "saved" }], "visited": [] }
```
```json
{ "signedIn": true, "total": 2, "passages": [{ "id": "01VISITE", "day": "2026-12-26", "status": "confirmed", "drink": "Flat white", "cafe": { "id": "01EXEMPLE", "…": "comme au Passeport" }, "note": "En terrasse.", "photo": "/api/visits/01VISITE/photo/" }], "next": null, "friendsHere": "lea et 2 amis ont un tampon ici." }
```

- Plusieurs bons utilisables : `bon` est celui qui finit le plus tôt, `count` les compte tous.
- À visiter : photo, horaires et position sont dans `/api/cafes.json`, par `id`. Un café fermé pour de bon n'y est plus, d'où le nom et l'adresse ici.
- Le journal est la seule route où sort une note privée, pour son auteur. La photo demande la même session. Trente passages par tranche : `next` se repasse tel quel dans `apres`, avec les mêmes filtres. Vide ou absent : la première tranche. Illisible : 400 (`{ "error": "apres invalide" }`), jamais la première tranche à la place d'une suite ; l'app repart alors du début.
- Filtres du journal : `cafeId`, `ville` (identifiant), `statut` (`confirmed`, `declared`, `souvenir`), `annee`. Sans `cafeId`, la première tranche porte aussi `filters` (`cities`, `years`, `statuses`) et `cafes`, la liste « Mes cafés » (`passages`, `lastDay`, `status`, `quartier`). `lastDay` : `AAAA-MM-JJ`, `AAAA-MM` pour un souvenir daté au mois, `null` sans date. `cafes` dit aussi à la carte ce qui est déjà visité.
- `friendsHere` (ajouté le 29/12/2026) : avec `cafeId`, la première tranche porte la phrase de la fiche du site, toute faite et sans date (« lea a un tampon ici. », « lea et 2 amis ont un tampon ici. », « Un ami a un tampon ici. »), ou `null` si aucun ami n'y a de tampon. Seuls comptent les amis acceptés dont on voit les passages : si l'un des deux les cache, il n'y est pas. L'app l'affiche telle quelle, sans compter ni nommer personne elle-même. Absent d'une suite (`apres`), du journal sans `cafeId` et du contrat public.

### Année et mois

```json
{ "signedIn": true, "year": 2026, "passages": 36, "shareText": "Mon année 2026 en cafés : 12 cafés différents, 8 tampons sur place.", "quartiers": ["Centre", "Outremeuse"], "stickers": [{ "id": "bronze:liege", "…": "comme au Passeport" }],
  "screens": [{ "id": "cafes", "title": "Tes cafés", "value": 12, "name": null, "unit": "cafés différents", "note": "36 passages…", "recap": "cafés différents" }, { "id": "boisson", "title": "Ta boisson la plus prise", "value": null, "name": "Flat white", "unit": "notée 6 fois cette année", "note": null, "recap": "boisson la plus prise" }] }
```
```json
{ "signedIn": true, "off": false, "month": "2026-12", "label": "décembre 2026", "current": true, "previous": "2026-11", "next": null, "passages": 13, "figures": [{ "value": 13, "unit": "passages" }], "lines": [{ "id": "boisson", "title": "Ta boisson du mois", "name": "Flat white", "note": "4 de tes 6 boissons notées, soit 67 %" }], "shareText": "Mon mois de décembre 2026 en cafés…" }
```

- Un écran sans donnée n'est pas dans la liste. `value` est un chiffre à compter, `name` un nom : l'un des deux est toujours `null`. `recap` : son libellé dans le récapitulatif, ou `null` s'il n'y est pas.
- L'année ne donne que le nombre de stickers secrets, jamais lesquels.
- `off` vrai : les manies sont coupées sur cet appareil. Le réglage est un cookie de la webview (`wc_manies`) : la requête doit le porter.

### Stickers en attente

`POST /api/me/stickers/`, sans corps, quand le Passeport répond `pending` vrai. Elle appelle la fonction que le passeport du site appelle à son ouverture : mêmes stickers, mêmes woffees, aucune règle à part.

```json
{ "signedIn": true, "stickers": [{ "id": "bronze:liege", "name": "Liège · Bronze", "description": "5 cafés de Liège.", "family": "ville", "art": "/brand/stickers/png/02-bronze-5.png", "seen": true }], "woffees": 420 }
```

`stickers` : ceux que cet appel vient de donner, à révéler. Renvoyée, ou envoyée deux fois en même temps, elle ne donne et n'annonce rien de plus. Si la réponse se perd, relire le Passeport : les stickers y sont. Sans session : 401. L'app relit ensuite le Passeport.

Au-delà de 20 appels par minute : 429, avec `Retry-After: 60`, et rien n'est attribué. Ce n'est pas une panne (503) : l'app ne montre pas d'erreur, attend ce délai, puis relit le Passeport ; `pending` dit s'il reste quelque chose à demander.

### Relevé, amis, contributions, réglages

```json
{ "signedIn": true, "woffees": 370, "entries": [{ "day": "2026-12-26", "label": "Visite chez Kawa", "amount": 30, "balance": 370 }] }
```
```json
{ "signedIn": true, "handle": "lea-cafe", "shareUrl": "/fr/membres/lea-cafe/", "hidesVisits": false, "sees": "Une fois amis, chacun voit…", "incoming": [{ "id": "01DEMANDE", "name": "max", "url": null }], "outgoing": [],
  "friends": [{ "id": "01AMI", "name": "noe", "url": null, "cafes": 4, "last": [{ "name": "Kawa", "url": "/fr/belgique/liege/kawa/", "week": "cette semaine" }] }], "board": [{ "rank": 1, "name": "lea-cafe", "cafes": 5, "me": true }] }
```
```json
{ "signedIn": true, "contributions": [{ "id": "01PROPOSITION", "day": "2026-12-20", "name": "Chez Test", "url": null, "kind": "new_place", "kindLabel": "Nouveau café", "status": "pending", "statusLabel": "En attente", "message": null, "canWithdraw": true }] }
```
```json
{ "signedIn": true, "email": "lea@example.test", "handle": "lea-cafe", "publicName": "Léa", "lang": "fr", "profileUrl": "/fr/membres/lea-cafe/", "profilePublic": true, "rankingOptIn": true, "friendsHideVisits": false, "emailRecap": true, "visitQuestions": true,
  "device": { "dhab": true, "dhabSince": null, "manies": true, "pres": true }, "blocked": [{ "id": "01MEMBRE", "name": "Membre", "since": "2026-12-01" }] }
```

- Relevé : rendu en entier, sans tranches, comme la page. Limite connue : la réponse grandit avec le compte.
- Amis : `cafes` vaut `null` et `last` est vide quand l'un des deux cache ses passages. Une demande envoyée ne dit jamais si le pseudo existe : l'app ne l'invente pas. `board` est vide sans ami.
- Réglages : `device` vient de cookies propres à la webview. Les rappels et alertes de l'iPhone ne sont pas ici, ils vivent sur l'appareil.

### Document, passage, souvenirs

`GET /api/me/document/` : `{ "signedIn": true, "handle": null, "given": "Ada", "surname": "Lovelace", "signature": "Ada Lovelace", "city": "Liège", "memberNo": "1234 5678", "stickers": 3, "image": null, "since": "2026-12-20", "mrz": ["P<WOFFEE<LOVELACE<<ADA<…", "12345678<…"] }`. `mrz` : deux lignes de 44 signes, décoratives. Un nom ou une ville inconnus valent `null`.

- **Remplir mon passeport** : pas de lecture à part. Les cafés viennent de `/api/cafes.json?city=`, ceux déjà faits de `cafes` dans `GET /api/me/journal/`. 60 cafés au plus par envoi ; `visitedOn` vaut un jour, un mois (AAAA-MM), ou rien.
- **Passeport d'une autre ville** : `cities` du Passeport, puis `GET /api/me/journal/?ville=`.
- **Corriger un passage** : note et photo se remplacent, elles ne s'effacent pas (un champ vide ne change rien), comme sur le site. Seule la suppression du passage les enlève.

### Avis d'un café

`GET /api/reviews/?cafeId=` : `{ signedIn, reviews, tags, labels, mine, form }`, privé, même pour un invité. 400 sans `cafeId`, 503 en panne de session (les avis d'un auteur bloqué ressortiraient).

- `reviews` : `id`, `body`, `tags`, `createdAt`, `updatedAt`, `author`, `handle` (`null` : profil privé, pas de lien), `reply`. Les auteurs que le membre a bloqués n'y sont pas.
- `labels` : le nom de chaque étiquette citée. `mine` : l'avis du membre ; un `status` autre que `published` veut dire « masqué le temps d'être relu ».
- `form` : `null` sans session. `{ "canWrite": true, "max": 280, "groups": [{ "name": "À boire", "tags": [{ "tag": "espresso", "label": "Bon espresso" }] }] }`. `canWrite` faux : il faut d'abord un tampon confirmé ici. `groups` vide : on écrit directement.

### Proposer un café ou une correction

`GET /api/contributions/form/?cafe={id}` : public, cinq minutes de cache. Le formulaire se remplit sans compte ; l'envoi en demande un. Sans `cafe`, un nouveau café. 404 si la fiche n'est pas visible.

`{ "cafe": { id, name, address, postalCode, status, "hours": [{ weekday, opens, closes }] }, "kinds": [{ kind, label, detail }], "attributes": [{ id, label, "present": true }], "texts": { "days": "Quels jours sont à corriger ?", … } }`. `weekday` : 0 pour lundi. `texts` : tous les mots de la page, par leur clé dans `src/i18n/fr.json` sans `contrib.`.

Envoi, `POST /api/contributions/`, en plus de `type`, `cafeId` et `cle` (8 à 64 lettres, chiffres ou tirets, tirée une fois par proposition : la même ne crée rien deux fois). `texte` (500 caractères) et `photo` sont acceptés partout.

| `type` | Champs |
|---|---|
| `hours` | `jour` répété (0 à 6) ; par jour `j0` = `open`, `closed` ou `unknown` ; ouvert : `j0-o1`, `j0-c1`, et avec `j0-deux=oui`, `j0-o2`, `j0-c2` |
| `exception` | `date` (AAAA-MM-JJ), `etat` = `open` ou `closed` ; ouvert : `ex-o1`, `ex-c1` |
| `closure` | `etat` = `temporary`, `permanent` ou `reopened` (si la fiche n'est pas `published`) ; `du`, `au` facultatifs ; `texte` obligatoire pour `permanent` |
| `address` | `adresse`, `cp?`, `demenage` = `oui` ou `non` |
| `attribute` | `attribut`, `valeur` = `yes`, `no` ou `unknown` |
| `photo` | `photo`, `usage` = `proof` ou `gallery` ; galerie : `credit`, et `droits`, `publication`, `personnes` à `oui`, trois accords cochés par le membre, jamais d'avance |
| `other` | `texte` |
| `new_place` | `nom`, `ville`, `adresse` ou `lien`, `texte?`, `photo?`. 409 avec `matches` : des fiches ressemblent ; `autre=oui` confirme que c'est une autre adresse |

201 : créée. 200 : déjà reçue. 429 : trop d'envois (texte simple ou `{ error, message }`). 413 : plus de 9 Mo.

### Membre et classement

`GET /api/members/{pseudo}/` : la page publique d'un membre. 404 `{ "error": "not_found" }` si le profil est privé ou inconnu, sans distinguer. Un ami au profil privé n'a pas de page : son nombre de cafés et ses trois derniers tampons sont dans `GET /api/me/friends/`.

`{ signedIn, handle, rank, cafes, stickerCount, friend, sees, crowns, visas, stickers, stamps, reviews }`. `rank` : `null` si le membre ne participe pas au classement. `friend` : `null` pour un invité, sinon `state` = `self`, `none`, `out` (demande envoyée), `in` (demande reçue, `id` pour y répondre), `friends` ou `blocked` (par qui lit ; l'inverse ne se voit jamais). `sees` : la phrase à montrer avant de demander. `crowns[].art` : `null` pour la tasse couronnée. `stamps` : les cafés confirmés, sans date. `reviews` : vingt au plus, vide si l'auteur est bloqué, `month` en AAAA-MM.

Demander, accepter, bloquer : `POST /api/friends/`. **Lien d'invitation** : `shareUrl` de `GET /api/me/friends/`, c'est-à-dire la page publique du membre ; `null` tant que le profil est privé ou sans pseudo. `?ami=` n'est pas une invitation, c'est le retour d'une action sur le site.

`GET /api/leaderboard/` : lisible sans compte. `?periode=mois` (mois civil de Bruxelles) ou `?ville=liege`, jamais les deux ; une ville inconnue rend le classement global. `{ signedIn, "period": "all", "city": null, "cities": [{ slug, name }], "rows": [{ rank, handle, cafes, woffees, url, me }], "me": { rank, cafes, woffees, rankingOptIn, url, "next": { handle, cafes, passes } } }`. `me` : `null` pour un invité. Sans participation, `rank` est son rang, que lui seul lit, et `next` vaut `null`. `passes` : ces cafés suffisent pour passer devant ; sinon ils le rejoignent.

### Connexion

Les routes de Better Auth suffisent, aucune n'est à écrire. JSON dans les deux sens. Chaque réponse réussie pose le cookie de session (`__Secure-better-auth.session_token`, trente jours) : l'app le garde dans le magasin de cookies de ses requêtes, et le partage avec la webview tant qu'il en reste une. Toujours envoyer `Origin: https://wheres.coffee` : sans lui, un envoi qui porte un cookie est refusé (403).

| Geste | Route | Corps |
|---|---|---|
| Apple | `POST /api/auth/sign-in/social` | `{ "provider": "apple", "idToken": { "token": "…", "nonce": "…", "user": { "name": { "firstName": "…", "lastName": "…" } } } }`. `nonce` : la valeur en clair ; Apple reçoit son SHA-256 en hexadécimal. Le nom ne vient qu'à la première connexion |
| Google | `POST /api/auth/sign-in/social` | `{ "provider": "google", "idToken": { "token": "…", "nonce": "…" } }`, jeton demandé avec l'identifiant iOS (`GOOGLE_IOS_CLIENT_ID`, `src/lib/app.ts`) |
| Recevoir un code | `POST /api/auth/email-otp/send-verification-otp` | `{ "email": "…", "type": "sign-in" }` |
| Donner le code | `POST /api/auth/sign-in/email-otp` | `{ "email": "…", "otp": "123456" }` ; refus : `code` = `INVALID_OTP`, `OTP_EXPIRED` ou `TOO_MANY_ATTEMPTS` |
| Recevoir un lien | `POST /api/auth/sign-in/magic-link` | `{ "email": "…", "callbackURL": "/fr/profil/" }` |
| Session en cours | `GET /api/auth/get-session` | `null` sans session. Pour savoir qui est là, préférer `GET /api/me/`, qui dit une panne |
| Se déconnecter | `POST /api/auth/sign-out` | `{}` |

Code : dix minutes, trois essais. Lien : quinze minutes, une fois. Lien universel : il ouvre l'app sur `/api/auth/magic-link/verify?token=…` ; l'app fait elle-même ce `GET` avec ses cookies, la session arrive dans la réponse (302 vers `callbackURL`, ou `errorCallbackURL` avec `?error=`). Si iOS l'ouvre dans le navigateur, c'est là que la personne est connectée : le code reste le chemin le plus sûr. 429 : quinze essais par minute et par adresse IP. Cinq e-mails par heure et par adresse, liens et codes ensemble : au-delà, 429 aussi, avec `Retry-After` (secondes, jusqu'à 3600) et `{ "code": "TOO_MANY_MAILS", "message": "Trop de demandes pour cette adresse. Réessaie dans 42 minutes." }` ; rien ne part et le dernier code reçu marche encore. Même réponse avec ou sans compte. Sans ce `code`, le 429 est celui de l'IP (`X-Retry-After`) : une attente par adresse ne doit pas bloquer les autres adresses.

Déjà dans l'app : `mobile/ios/App/App/SignInPlugin.swift` ouvre les fenêtres d'Apple et de Google et rend le jeton et le nonce ; `App.entitlements` porte « Se connecter avec Apple » et le domaine `applinks:wheres.coffee` ; l'identifiant est `coffee.wheres.app`. Supprimer son compte et décider dans la Gestion demandent une connexion de moins de 24 h.

### Pages de texte

`GET /api/pages/{page}.json` : `methode`, `horaires`, `confidentialite`, `conditions`, `mentions-legales`. Public, cinq minutes de cache. Le texte vient de la page du site, rendue au moment de la lecture (`src/lib/text-page.ts`) : une seule source, rien à recopier dans l'app. `{ page, url, title, updated, blocks }`.

| `type` | Contenu |
|---|---|
| `heading`, `text` | `spans`, `id?` (ancre : `amis`, `mesure`, `suppression`) |
| `list` | `items` : une liste de `spans` par point |
| `table` | `caption`, `head` (textes, vide si la première colonne sert d'intitulé), `rows` : lignes, cellules, `spans` |
| `consent` | l'emplacement des boutons de mesure du site : l'app y met son propre réglage |

Un `span` : `text`, et selon le cas `href` (adresse du site, `https:` ou `mailto:`), `strong`, `em`, `code`. Un `type` inconnu se saute. Sans réseau, l'app montre la dernière copie reçue.

### Espace gérant et revendication

Le droit est vérifié à chaque appel, en base. `POST` : formulaire et `Accept: application/json`. Une demande ne donne aucun droit ; seule une décision humaine en donne.

- `GET /api/claims/?cafeId=` : `{ "signedIn": true, "cafe": { id, name }, "domain": "cafe.be", "email": "lea@example.test", "state": "none", "claim": null }`. `state` : `none`, `pending` ou `manager`. `domain` : `null` si aucun site officiel n'est connu, la preuve par le site est alors indisponible. `claim` (en attente) : `{ id, proEmail, proofType, challengeToken, sentOn }`. Le code se publie en TXT sur `_wheres-coffee.{domain}` ou dans `https://{domain}/.well-known/wheres-coffee.txt`.
- `POST /api/claims/` : `cafeId`, `role`, `proEmail`, `proofType` = `domain_challenge`, `phone_callback` (`proofRef` : le numéro) ou `document` (`document` : PDF ou photo, 8 Mo). 201 `{ claim: { id, status, challengeToken } }`, ou `{ error }` 404, 409 (déjà gérant, déjà demandé), 422.
- `GET /api/owner/` : `cafes` (`id`, `name`, `address`) et `claims` (`cafeId`, `cafeName`, `sentOn`, `status`, `statusLabel`).
- `GET /api/owner/{cafe}/` : 403 sans droit sur ce café. `cafe` (coordonnées et `url`), `pending` (`name`, `address` proposés, nombre de `photos`), `hours`, `exceptions` à venir, `reviews` (trente au plus, `reply`), `seen` (`infos`, `hours`) : l'état lu, à renvoyer tel quel.
- `POST /api/owner/{cafe}/` : une `section` par envoi. `{ "pending": true }` : vérifié avant d'être publié ; `false` : déjà en ligne. `vu`, facultatif pour `infos` et `hours` : la valeur `seen` de même nom ; si la fiche a changé depuis, 409 et rien n'est écrit. `{ error }` 403, 404, 409, 422.

| `section` | Champs |
|---|---|
| `infos` | `phone`, `website`, `instagram`, `facebook` (liens en https), `name`, `address`. Un champ absent ne change rien, un champ vide efface (sauf nom et adresse) |
| `hours` | **toute la semaine**, elle remplace l'ancienne : `opens-0`, `closes-0`, second créneau `opens-0-2`, `closes-0-2`, `closed-0`. Un jour absent est fermé |
| `exception` | `date`, `closed` = `on`, ou `opens` et `closes` ; `note?`. Remplace celle du même jour |
| `photo` | `photo` (JPEG, PNG, WebP, 8 Mo), `credit?`, `rights` = `on`, coché par la personne |

Valider un bon au comptoir : `POST /api/shop/validate/`. Répondre à un avis : `POST /api/reviews/{id}/reply/`.

### Gestion

Rôle administrateur, relu en base à chaque appel : 401 sans session, **404 pour tout autre membre**, comme une adresse qui n'existe pas. L'app ne montre l'entrée que si `admin` vaut `true` dans `GET /api/me/`. Aucun membre n'est nommé.

- `GET /api/gestion/contributions/` : `?statut=`, `?type=`, `?ville=`, `?cafe=`, sans filtre tout ce qui est à traiter. `total`, `active`, `filters` (les choix et leurs libellés), `reopen` (fermetures dont la fin est passée), `contributions` : `id`, `name`, `city`, `kind`, `kindLabel`, `status`, `statusLabel`, `says`, `reports` (signalements identiques, celui-ci compris), `conflict`, `photo`, `receivedAt`, `late`. Cent au plus avec un statut.
- `GET /api/gestion/contributions/{id}/` : la fiche (`cafe`), le tableau `rows` (`label`, `before`, `after`, `changed`) ou la phrase `says`, le mot du membre `text`, `photo`, `near` (déjà au guide ?), `twins`, `history`, `source`, `memberReason`, `next` (la suivante, une fois tranchée) et `decision`. `value` : la proposition brute, pour préremplir « Corriger ».
- `decision` : `actions` permises ici, `confirm` (vrai : se reconnecter avant de décider), `blocked` (ce qui empêche de valider), `warning`, `managerMustKnow` (cocher « Le gérant de cette fiche est prévenu »), `undoNote`.
- `GET /api/gestion/historique/` : `decisions` (`id`, `action`, `name`, `kindLabel`, `by`, `at`) et `next`, à renvoyer dans `?avant=`.
- `GET /api/gestion/photo/{id}/` : l'image d'une proposition, avec la session.

`POST /api/gestion/contributions/` : `id`, `action`, et selon l'action les champs du tableau. `{ message }` à montrer, ou `{ error }` : 403 `confirmer`, 422 avec la phrase à montrer.

| `action` | Champs |
|---|---|
| `accept` | `source` (comment c'est vérifié), `gerant=oui` si `managerMustKnow`, `avec` répété (`twins` ouverts à régler aussi) |
| `correct` | comme `accept`, plus les champs du sujet (voir « Proposer ») ; pour une photo, `credit` |
| `refuse` | `raison`, lue par le membre ; `avec` |
| `duplicate` | `de` : la proposition gardée |
| `undo` | `raison?`, `gerant=oui` si `managerMustKnow` |
| `review`, `reopen` | rien de plus |

### Ville, tours de quartier, sélections

`GET /api/cities/{ville}.json` : public, cinq minutes de cache, 404 si la ville n'est pas publiée ou n'a pas de café. `slug`, `name`, `countryName`, `url`, `cafeCount`, `intro` et `method` (paragraphes), `faq` (`q`, `a`, `links`), et `pages` : chaque sélection (`kind` : `cafes`) et chaque quartier (`quartier`) qui a au moins trois cafés, comme sur le site.

Une page : `slug`, `url`, `label`, `title`, `intro`, `faq`, `sticker` (PNG du quartier, ou `null`), `tourMeters` (longueur du tour à vol d'oiseau, `null` hors quartier) et `cafes`, dans l'ordre de marche pour un quartier : `id`, `name`, `fact`, `note`, `hours` (`day`, `slots`). Photo, position et ouverture : `/api/cafes.json`, par `id`. Cafés déjà vus : `cafes` de `GET /api/me/journal/`.

« Ouverts aujourd'hui » se calcule dans l'app avec les horaires de `/api/cafes.json`. La source de chaque annonce est dans le détail du café.

## Accueil

Trois lectures, une seule logique (`src/domain/accueil.ts`) : le site mobile, le bureau et l'app montrent la même une. Les cafés y sont des identifiants ; photo, horaires, position, `likes` et `visites` sont dans `/api/cafes.json?city=`.

`GET /api/villes.json` : `cities`, par pays puis par nom. `slug`, `name`, `countryName`, `lat`, `lon`, `timezone`, `cafeCount`, `url`, `stamp` (PNG ou `null`), `map` (SVG du site ou `null` : prendre le timbre). Une ville non publiée ou sans café n'y est pas. Une seule ville : pas de sélecteur.

`GET /api/accueil/{ville}.json`, public :

| Champ | Sens |
|---|---|
| `issue` | Le « N° » du magazine, semaine ISO. |
| `covers` | Cinq adresses au plus, la première est la une : une adresse ouverte ce jour-là, d'abord celles dont la couverture est une photo de Quentin, à tour de rôle. `angle` : un fait de la fiche. |
| `selection` | `title`, `intro` (le mot de la rédaction, sinon une ligne propre au thème ; `null` seulement pour un dossier libre sans texte), `cafes` (les deux adresses de l'aperçu), `count`, `url` (`null` : deux liens directs ; une page de thème porte `?dabord=` et commence par les deux adresses de l'aperçu), `featured` (à placer avant le rappel), `until`, `list` (tous les cafés dans l'ordre de la page, `count` éléments, quand `url` est une page `selections/{id}/` ; `null` sinon), `pose` (le dessin du grain selon le thème, sans extension : `/brand/mascots/{pose}.svg`). `notes` : `[{ cafe, text }]`, un mot par café dans l'ordre de `list` (de `cafes` si `list` est `null`), la première phrase de la rédaction, comme sur la page du site ; un café sans texte n'y est pas, sa ligne disparaît. `null` : la rubrique disparaît. |
| `quartier` | `name`, `url`, `cafeCount`, `tourMeters` (à vol d'oiseau), `sticker`, `cafe`. Peut être `null`. |
| `until` | Prochain changement de sélection. Une réponse gardée au-delà se relit avant d'afficher la sélection. |

`GET /api/me/accueil/?ville=`, membre, jamais en cache partagé :

| Champ | Sens |
|---|---|
| `front` | `escale`, `carnet` (tampon confirmé depuis moins de deux heures dans cette ville), `dhab` ou `magazine`. |
| `cover` | L'adresse du magazine pour ce membre : la même règle que `covers`, et inédite quand aucune photo de Quentin n'est disponible. |
| `suggestion` | `usual` (`line` : « Ton café du mercredi matin. », `reason`, `drink`, `closed`), `different`, `surprise`. Une envie `null` ne s'affiche pas. Dès qu'elle est à l'écran, l'app envoie `action=vue` à `POST /api/comme-dhab/` ; un appui sur une envie, `action=touche` : sans eux, la mise en silence après trois jours ignorés ne joue pas. Le même `POST` sans `action` la masque jusqu'à minuit dans la ville consultée ; `action=annuler` la ramène (204). Ni l'un ni l'autre ne touche au réglage durable. |
| `stamp` | La visite : `cafe`, `time` (heure de la ville), `first`, `count`, `until` (fin de « Dans ton carnet », deux heures après le tampon), `progress`, `stickers` gagnés depuis. L'heure est celle du premier tampon du jour : un second passage le même jour ne rouvre pas cette une. |
| `reminder` | Un seul : `bon` (finit dans la semaine ; écrire « Jusqu'au » avec `lastDay`, `endsAt` est une fin exclue), `objectif` (`left`, `cafe` quand une seule adresse manque ; `sticker` : celui qu'on vise, en couleurs) ou `premier`. Avec `front: carnet`, seul un `bon` se rappelle : sinon `null`, et rien ne le remplace. |
| `hidden` | Ajouté le 30/12/2026. `true` : « Comme d'hab ? » a été masquée jusqu'à minuit et il y aurait de quoi la montrer. L'app peut proposer « La revoir » (`action=annuler`). |
| `nearby` | « À deux pas » : bons à utiliser et « À visiter ». L'app choisit seule, avec les règles de `src/lib/pres.ts`. `saved` (ajouté le 30/12/2026) : l'adresse est aussi « À visiter » ; quand le bon finit page ouverte, elle reste, sous ce motif. Aucune position n'est envoyée. |

L'app garde ces réponses **par ville** et jette celle d'une ville quittée entre-temps. Une ville inconnue répond 404 : revenir au choix de ville, jamais à Liège.

Le jour, le numéro, la une, la sélection de la semaine, les horaires et les habitudes suivent l'heure de la ville (`timezone`), les fériés son pays (`src/lib/jours-feries.ts`). Un pays sans liste n'a aucun férié : sa liste s'ajoute avant de publier sa première ville. Les bornes d'une sélection programmée sont des instants.

## Carte

`/api/cafes.json` suffit pour les points, les filtres, l'état d'ouverture, la photo et la distance (calculée sur l'appareil). Il n'y manque que ce qui dépend du membre : « déjà visité » vient de `cafes` dans `GET /api/me/journal/`. Le point important d'une photo recadrée (`focal`) y est aussi, pour la première photo ; `null` : l'app choisit seule, sans rien deviner du sujet.

## Écritures existantes

L'app se sert des routes du site, avec sa session, en formulaire. `Accept: application/json` donne la réponse JSON quand la colonne en décrit une ; sinon la route redirige. Une écriture ne se rejoue pas d'elle-même après une réponse perdue : relire d'abord. L'en-tête facultatif `x-wc-who` dit pour quel membre l'app écrit : 409 `autre_compte` si ce n'est plus lui (docs/api-mobile-tout-natif.md).

| Geste | Route | Champs | JSON |
|---|---|---|---|
| Ami : demander | `POST /api/friends/` | `action=request`, `handle` | `{ ok, id? }` ou `{ error, message }` |
| Ami : accepter, annuler ou retirer, bloquer | `POST /api/friends/` | `action=accept`, `drop` ou `block`, `id` | pareil |
| Avis : écrire ou modifier | `POST /api/reviews/` | `cafeId`, `body`, `tags` (répété) | `{ review, woffees, secrets }` ou `{ error }` 403, 404, 422 |
| Avis : supprimer le sien | `POST /api/reviews/{id}/delete/` | | `{ balance }` ou `{ error }` 404 |
| Avis : signaler (même sans compte) | `POST /api/reviews/{id}/report/` | `reason?` | `{ reported }` ou `{ error }` 404 |
| Avis : bloquer son auteur | `POST /api/reviews/{id}/block/` | | `{ blocked }` ou `{ error }` 404, 422 |
| Avis : répondre (gérant du café) | `POST /api/reviews/{id}/reply/` | `body`, 500 caractères | la réponse, ou `{ error }` 403, 404, 409, 422 |
| Proposer (Éclaireurs) | `POST /api/contributions/` | `type`, `cle`, `cafeId?`, champs du sujet, `photo?`, `autre?` | `{ id }` ou `{ error, message, matches? }` |
| Retirer une proposition | `POST /api/contributions/retirer/` | `id` | `{ withdrawn }`, ou 409 `{ error }` si elle est tranchée ou pas à soi |
| Répondre à la question du ticket | `POST /api/contributions/question/` | `visite`, `reponse` (`yes`, `no`, `unknown`, `skip`) | `{ ok }` |
| Pseudo, profil public, classement | `POST /api/profile/` | `handle?`, `profilePublic?`, `rankingOptIn?` (`on` ou `off`, absent : inchangé) | `{ handle, profilePublic, rankingOptIn }` ou `{ error }` |
| Tous mes réglages | `POST /api/me/settings/` | ce qui change, et rien d'autre : voir plus bas | les réglages relus, comme `GET`, ou `{ error }` 422, 409 |
| Se déconnecter | `POST /api/auth/sign-out` | corps JSON `{}`, en-tête `Origin` (voir « Connexion ») | `{ success }`, cookies effacés |
| Exporter mes données | `GET /api/account/export/` | | un fichier JSON |
| Supprimer mon compte | `POST /api/account/delete/` | connexion de moins de 24 h ; JSON `{ who? }` | `{ deleted }`, ou 403 `{ error: "confirmer", message }` : se reconnecter, puis redemander ; 409 `{ error: "autre_compte" }` |
| Date d'un passage | `POST /api/visits/{id}/date/` | `visitedOn` (AAAA-MM-JJ) | `{ visitedOn }`, ou 422 `{ error: "date", message }` : futur, doublon, ou passage confirmé sur place |
| Boisson d'un passage | `POST /api/visits/{id}/drink/` | `drink` (vide efface) | `{ drink }` |
| Note et photo d'un passage | `POST /api/visits/{id}/note/` | `note?`, `photo?` | `{ ok }` |
| Supprimer un passage | `POST /api/visits/{id}/delete/` | | `{ balance }` |
| Souvenirs | `POST /api/visits/past/` | JSON `{ cle?, items: [{ cafeId, visitedOn? }] }` | `{ added, woffees, newBadges, stickers, completedCities }` : `stickers` nomme et dessine `newBadges`, comme `POST /api/me/stickers/` |
| Échanger une offre | `POST /api/shop/redeem/` | `offerId`, `key` (ULID tiré par l'app : la même clé ne débite qu'une fois) | `{ id, code, balance, sticker }` ou `{ error }` |
| Échanger un sticker | `POST /api/shop/sticker/` | `stickerId` | `{ stickerId, price, balance }` ou `{ error }` |
| Bon à code comptoir utilisé | `POST /api/shop/used/` | `bon` | `{ id, usedAt }` ou `{ error }` |
| Secrets révélés | `POST /api/scc/reveal/` | | 204 |

**Réglages**, `POST /api/me/settings/` : un champ absent ne change pas, à la différence de la page Paramètres, qui envoie des sections entières.

| Champ | Valeur |
|---|---|
| `handle`, `publicName` | texte ; vide efface. Nom public : 40 caractères au plus |
| `lang` | `fr`, `nl`, `en` ou `es` |
| `emailRecap`, `visitQuestions`, `profilePublic`, `rankingOptIn`, `friendsHideVisits` | `on` ou `off` |
| `dhab`, `manies`, `pres` | `on` ou `off`, sur cet appareil (cookies) |
| `since` | `zero` repart de zéro aujourd'hui, `tout` annule |
| `unblock` | `id` d'un membre de `blocked` |

Profil public et classement exigent un pseudo (422). Un refus n'écrit rien, sauf `friendsHideVisits`, toujours enregistré d'abord : envoyer un réglage à la fois évite la question.

Écran par écran : `docs/api-mobile-tout-natif.md`. Autres lectures de l'app : `src/domain/member-page.ts`, `owner.ts`, `gestion-view.ts`, partagées avec les pages ; `src/lib/text-page.ts` ; tests `tests/integration/app-*.test.ts`.

Code : `src/domain/me.ts` (forme), `src/lib/member-json.ts` (session et cache), `src/pages/api/me/`. Les règles viennent des fonctions que lisent les pages (`loadPassport`, `offerState`, `stickerState`, `visibleGoals`, `loadToVisit`, `yearStory`, `monthStory`, `loadReleve`, `listFriends`, `loadSettings`). Tests : `tests/integration/me-routes.test.ts`.

## Pages du site embarquées dans l'app V3

Une page encore web est un écran de la pile native. L'app fournit la barre du haut, le retour, la barre du bas et le grain. Elle pose, dans un script au début du document (`WKUserScript`, `.atDocumentStart`), avant tout rendu :

```js
document.documentElement.dataset.shell = 'native';
document.documentElement.style.setProperty('--shell-bottom', '83px');
```

L'attribut ne compte qu'avec l'User-Agent de l'app (`data-app`). Sans lui, rien ne change : ni dans un navigateur, ni dans l'app actuelle.

| Sujet | Contrat |
|---|---|
| `--shell-bottom` | Tout ce que la barre native couvre en bas de la webview, zone sûre comprise. Par défaut : 72 px plus la zone sûre ; la barre de la refonte pose `max(92px, calc(68px + env(safe-area-inset-bottom)))`. Si la webview a déjà la barre dans sa zone sûre, l'app pose `env(safe-area-inset-bottom)`. L'app peut changer la valeur à tout moment (barre repliée, clavier). |
| Haut de page | Le site dégage `env(safe-area-inset-top)`. Une webview posée sous la barre du haut n'a rien à dire ; une webview qui passe derrière reçoit sa hauteur d'iOS, dans la zone sûre. |
| Titre | La barre native affiche `document.title` sans la fin « ` · Where's Coffee?` ». Quand le `h1` dit la même chose, il reste dans la page pour VoiceOver mais ne s'affiche plus. Quand il dit autre chose (`@pseudo` sur Moi, phrase d'accueil), il reste visible. |
| Retour | Les liens « ← » du corps et « Fermer » de l'année sont masqués. « Retour » entre deux étapes d'une proposition reste : il ne quitte pas la page. |
| Liens | L'app intercepte un lien dont le chemin (`pathname`) change et pousse un écran. Même chemin, autre `?` ou `#` : elle laisse faire le site (vues, filtres, ancres). Un formulaire reste au site, redirection comprise. |
| Transitions | Le site anime une vue de la même page et la suite d'un formulaire. Un écran ouvert ou refermé par l'app à travers le routeur (`appUrlOpen`, `history.back()`) arrive sans animation. Le geste `wc:swipe` est ignoré : c'est celui d'iOS. |
| Feuilles du site | Elles montent au-dessus de la page et gardent leurs commandes au-dessus de la barre native. `document.querySelector('[data-stamp]').click()` ouvre toujours « Où es-tu ? ». |
| Compte | `<meta name="wc-me">` : rempli, un membre ; vide, un invité ; absent, on ne sait pas (la session n'a pas pu être lue, la page est rendue comme pour un invité). Absent ne veut jamais dire déconnecté : l'app garde l'état qu'elle connaît. Même règle que le 503 de `/api/me/`. |
| Accord de mesure | La question suit le contenu, en fin de page, au lieu de le couvrir. Elle n'est ni montrée ni lue sur la Carte et sur l'année en cafés, qui remplissent l'écran : elle attend une autre page. Sans réponse, rien n'est mesuré, nulle part. |
| Solde | La pastille de woffees du Passeport est masquée : la barre native la porte. |

Code : `src/styles/app.css` (« Page embarquée »), `src/layouts/Base.astro` (titre), `src/scripts/router.ts` (`embedded`). Tests : `tests/e2e/app-mode.spec.ts`, « page embarquée ». Pour tout nouvel élément collé en bas de l'écran, partir de `var(--safe-bottom)`, jamais de `env(safe-area-inset-bottom)`.
