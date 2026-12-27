# « Comme d’hab ? » : le moteur d'habitudes

État au 27 décembre 2026. Phase 1 sur 6 (issue 189) : le moteur, `src/lib/habitudes.ts`. Phase 2 (issue 190) : une suggestion compacte dans Explorer. Phase 3 (issue 191) : trois envies depuis cette suggestion. Les deux sont décrites plus bas. Les phases 4 à 6 (issues 192 à 194) ne sont pas faites.

## Ce qu'il fait

À partir du journal du membre, de la liste des cafés et de l'heure qu'il est, il répond à trois questions :

| Fonction | Réponse |
|---|---|
| `habitudes` | les cafés où il va d'habitude ce jour-là ou à cette heure-ci, le plus net d'abord, chacun avec sa raison et un drapeau « ouvert pour sûr » |
| `commeDhab` | la suggestion : la première habitude dont le café est ouvert pour sûr, ou rien si deux cafés ouverts sont au coude à coude |
| `decouverte` | une adresse qu'il n'a jamais visitée, ouverte pour sûr, dans le quartier où il passe le plus |
| `suggestion` | ce qu'Explorer montre : une adresse au plus, ou rien |
| `intentions` | les trois envies quand il y a une suggestion : elle, une adresse proche de ses goûts, une surprise |

Ce sont des fonctions pures : pas de base, pas de réseau, pas de service d'IA, rien de gardé entre deux appels. Deux comptes à la suite ne peuvent rien se transmettre.

## Ce qui compte comme une visite

| Visite | Jour | Heure |
|---|---|---|
| Tampon confirmé sur place, le jour même | oui | oui, à l'heure de Bruxelles |
| Tampon confirmé un autre jour que celui de la visite, ou avant le 21/12/2026 (heure non gardée) | oui | non |
| Visite notée du jour | oui | non : on sait quand elle a été écrite, pas quand il y était |
| Visite passée datée au jour | oui | non |
| Visite passée datée au mois, ou sans date | non | non |

Une visite passée au mois ou sans date ne fonde jamais une habitude. Elle suffit en revanche pour qu'un café ne soit plus une découverte.

## Seuils

| Constante | Valeur | Pourquoi |
|---|---|---|
| `WINDOW` | 90 jours | une habitude d'il y a six mois n'en est plus une |
| `HALF_LIFE` | 30 jours | une visite d'il y a un mois pèse moitié moins qu'une visite d'hier |
| `MIN_DAYS` | 3 jours distincts dans le café | deux passages peuvent être un hasard |
| `MIN_MATCH` | 2 de ces jours le même jour de la semaine, ou 2 à cette heure-ci | sinon l'habitude existe peut-être, mais pas maintenant |
| `SLOT` | 90 minutes avant ou après, dans la même journée | « à cette heure-ci », sans exiger la minute |
| `MARGIN` | 80 % | parmi les cafés ouverts, si le second dépasse 80 % du score du premier, l'historique se contredit : on ne propose rien |

Le score d'un café est la somme, sur ses visites, du poids de récence multiplié par 1 si c'est le même jour de la semaine, plus 1 si c'est à cette heure-ci. Une visite qui n'a ni le jour ni l'heure ne pèse rien : un café fréquenté tous les après-midi ne passe pas devant celui du mardi matin. Un café et un jour ne comptent qu'une fois.

La boisson et le quartier ne changent pas ce score, par choix : la boisson accompagne la suggestion, le quartier sert à la découverte.

## Raisons

Chaque suggestion porte une raison que le membre peut vérifier dans son passeport :

- « 3 tampons un mardi à cette heure-ci en trois mois »
- « 4 tampons à cette heure-ci en trois mois »
- « 3 passages un mardi en trois mois » (« passages » : des visites notées peuvent en faire partie)
- « Pas encore dans ton passeport, dans ton quartier habituel »

La boisson habituelle n'est donnée que si le membre l'a déclarée au moins deux fois dans ce café, et plus souvent que toute autre. « Autre » n'est pas une boisson.

## Ce qui est écarté

- Un café qui n'est plus publié (fermé pour un temps, fermé pour de bon, retiré du guide).
- Un café où il est déjà passé aujourd'hui.
- Pour la suggestion, tout ce qui n'est pas « ouvert pour sûr » : horaires inconnus, jour férié sans annonce, jour particulier aujourd'hui (même annoncé ouvert), fermeture dans la demi-heure.
- Un quartier où il est passé moins de 3 jours distincts : pas de « quartier habituel ».

Si l'habituel est fermé, `commeDhab` rend l'habitude suivante parmi les cafés ouverts, sauf si deux d'entre eux sont au coude à coude ; `habitudes` garde l'habituel en tête avec `ouvert: false`, pour que l'écran puisse le dire.

## Réglages du membre

Le moteur reçoit `{ off, since }` et ne les stocke pas.

- `off` : refus des suggestions. Tout rend vide.
- `since` : jour de la remise à zéro. Seules les visites des jours suivants comptent. Le journal n'est ni lu autrement ni modifié. Un café déjà visité avant ce jour reste visité : il n'est pas proposé comme découverte.

Explorer ne les passe pas encore : le réglage durable et la remise à zéro sont la phase 4 (issue 192). Sur l'appareil, aucune migration ; sur le compte, il faut une migration, donc l'accord de Quentin. La phase 2 n'a qu'un geste, « Masquer pour aujourd'hui », gardé dans un cookie.

## Dans Explorer (phase 2)

Un bloc « Comme d'hab ? » sous les boutons, au-dessus des quartiers : la carte du café (photo, nom, ouverture), la raison, « Y aller » et « Masquer pour aujourd'hui ». Pas de nouvelle page, le tampon ne bouge pas.

| Situation | Ce qui s'affiche |
|---|---|
| Invité, ou membre sans habitude ce jour ni à cette heure | rien, Explorer comme avant |
| L'habituel est ouvert pour sûr | lui |
| L'habituel n'est pas ouvert pour sûr | « Pas d'ouverture confirmée chez … en ce moment. À la place : » (ou « … ferme bientôt ou a des horaires particuliers aujourd'hui », s'il est ouvert sans que ce soit sûr) puis l'habitude suivante, sinon une découverte de son quartier ; rien si aucune des deux |
| Deux habitudes ouvertes au coude à coude, que l'habituel soit ouvert ou non | rien |
| Un tampon ou une visite notée depuis moins de deux heures (`PAUSE`), dans n'importe quel café | rien |
| Une recherche ou un filtre posé | rien : il cherche autre chose |
| « Masquer pour aujourd'hui » | rien jusqu'au lendemain |

- **Ville** : celle où le membre a le plus de cafés visités, la même que la rangée des quartiers.
- **Masquer** : `POST /api/comme-dhab/` pose le cookie `wc_dhab` (le jour, un jour de vie, illisible par les scripts). Rien en base, donc pas de migration ; le geste ne suit pas le membre d'un appareil à l'autre.
- **Distance** : seulement après « Autour de moi », avec la position déjà lue pour trier la liste, sur l'appareil. Elle ne part jamais au serveur.
- **Cache** : la suggestion n'est calculée que pour un membre, dont la page part en `private, no-store`. La réponse d'un invité ne lit ni compte ni cookie.
- **Heure qui passe** : le téléphone refait le calcul d'ouverture chaque minute et retire la suggestion dès que l'ouverture n'est plus sûre.
- **Retour sur la liste** : Explorer reste en mémoire ; le routeur y reporte la suggestion que le serveur donne à ce moment-là (`sync`, `src/scripts/router.ts`), donc aucune après un tampon.
- **Mesure** : aucun événement, ni à l'affichage ni au clic.
- **Limite connue** : un second tampon le même jour dans le même café (« Rebonjour ! ») garde l'heure du premier ; les deux heures de silence partent donc du premier. Le dater demanderait une colonne, donc une migration.
- Le cœur « j'aime » n'est pas dans le bloc : il est sur la fiche.
- Tests : `tests/e2e/comme-dhab.spec.ts` (Chromium et WebKit), heure figée par le cookie `wc_maintenant`, lu par le serveur de dev seulement (`src/lib/comme-dhab.ts`).

Retour arrière : retirer le bloc `data-dhab-slot` d'`explore.astro` ; le moteur ne s'appelle nulle part ailleurs.

## Trois envies (phase 3)

Sous le titre, trois pastilles : « Comme d'hab », « Un peu différent », « Surprends-moi ». Une seule carte à la fois ; l'ancienne sort par son masque, la nouvelle se pose. Elles n'existent que s'il y a une suggestion, donc jamais pour un invité ni sur une liste filtrée. Changer d'envie ne touche ni aux filtres, ni à l'adresse de la page, ni au tampon.

| Envie | Adresse | Raison affichée |
|---|---|---|
| Comme d'hab | la suggestion de la phase 2 | celle de la phase 2 |
| Un peu différent | jamais visitée, où l'on sert sa boisson habituelle (dans son quartier habituel d'abord) | « Pas encore dans ton passeport. On y sert du matcha, comme tu en prends souvent » |
| | sinon jamais visitée, dans son quartier habituel | « Pas encore dans ton passeport, dans ton quartier habituel » |
| | sinon déjà visitée, dans son quartier habituel, hors de ses habitudes du moment | « Dans ton passeport, dans ton quartier habituel, mais pas dans tes habitudes » |
| Surprends-moi | jamais visitée et hors de son quartier habituel, sinon jamais visitée, sinon n'importe laquelle hors de ses habitudes | « Pas encore dans ton passeport, hors de ton quartier habituel », « Pas encore dans ton passeport », « Dans ton passeport, mais pas dans tes habitudes » |

- **Les mêmes garde-fous pour les trois** : ouvert pour sûr, pas visité aujourd'hui, et pas un café où il passe déjà souvent (3 jours en trois mois, quel que soit le jour ou l'heure). Trois adresses différentes, jamais deux fois la même.
- **Sa boisson** : dite au moins deux fois en trois mois, et plus que toute autre. Elle n'est citée que si une étiquette sourcée du guide prouve qu'on la sert : aujourd'hui le matcha et le café filtre. Pour les autres boissons, c'est le quartier qui explique.
- **La surprise tourne avec le jour**, sur la liste du guide et non sur ce qui est ouvert à l'instant : ni hasard, ni « au plus proche », et elle ne change pas dans la journée parce qu'un autre café ouvre. Un décalage par semaine évite le même café tous les mardis.
- **L'envie choisie reste** quand le routeur relit la liste (retour d'une fiche, app rouverte).
- **Épuisement** : une envie sans adresse dit « Rien d'autre d'ouvert pour sûr en ce moment. » et garde « Masquer pour aujourd'hui ». Si l'heure passe et qu'une adresse n'est plus sûre, sa carte laisse la place à cette phrase ; si c'est l'habituel, tout le bloc s'en va, comme en phase 2.
- **Sans JavaScript** : chaque pastille recharge la liste avec `?dhab=different` ou `?dhab=surprise`, tri gardé.
- **Mesure** : toujours aucun événement, ni au choix d'une envie ni au clic.
- Le ticket d'après-tampon (issue 151) n'est pas touché.

Retour arrière de la phase 3 seule : dans `explore.astro`, ne garder que le panneau `dhab` et retirer la rangée `dhab-picks`.

## Limites

- Aucune position : ni GPS, ni distance, ni « au plus proche ». Une découverte se départage dans l'ordre du guide.
- Tout est à l'heure de Bruxelles, comme le statut d'ouverture.
- Une seule ville à la fois : la liste des cafés passée au moteur est celle d'une ville.
- Le moteur ne doit jamais tourner dans une page mise en cache pour tous : son résultat dépend du membre.
- Le résultat ne va ni dans la mesure d'audience ni dans un journal.
- Tests : `tests/unit/habitudes.test.ts`, sur des données fictives.
- Une boisson autre que le matcha ou le café filtre n'explique jamais « Un peu différent » : la liste d'Explorer ne charge pas la carte relevée des cafés.
