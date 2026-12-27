# « Comme d’hab ? » : le moteur d'habitudes

État au 27 décembre 2026. Phase 1 sur 6 (issue 189) : le moteur, `src/lib/habitudes.ts`. Phase 2 (issue 190) : une suggestion compacte dans Explorer, décrite plus bas. Les phases 3 à 6 (issues 191 à 194) ne sont pas faites.

## Ce qu'il fait

À partir du journal du membre, de la liste des cafés et de l'heure qu'il est, il répond à trois questions :

| Fonction | Réponse |
|---|---|
| `habitudes` | les cafés où il va d'habitude ce jour-là ou à cette heure-ci, le plus net d'abord, chacun avec sa raison et un drapeau « ouvert pour sûr » |
| `commeDhab` | la suggestion : la première habitude dont le café est ouvert pour sûr, ou rien si deux cafés ouverts sont au coude à coude |
| `decouverte` | une adresse qu'il n'a jamais visitée, ouverte pour sûr, dans le quartier où il passe le plus |
| `suggestion` | ce qu'Explorer montre : une adresse au plus, ou rien |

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

## Limites

- Aucune position : ni GPS, ni distance, ni « au plus proche ». Une découverte se départage dans l'ordre du guide.
- Tout est à l'heure de Bruxelles, comme le statut d'ouverture.
- Une seule ville à la fois : la liste des cafés passée au moteur est celle d'une ville.
- Le moteur ne doit jamais tourner dans une page mise en cache pour tous : son résultat dépend du membre.
- Le résultat ne va ni dans la mesure d'audience ni dans un journal.
- Tests : `tests/unit/habitudes.test.ts`, sur des données fictives.
