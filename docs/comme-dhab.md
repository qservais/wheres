# « Comme d’hab ? » : le moteur d'habitudes

État au 27 décembre 2026. Phase 1 sur 6 (issue 189) : le moteur, `src/lib/habitudes.ts`. Phase 2 (issue 190) : une suggestion compacte dans Explorer. Phase 3 (issue 191) : trois envies depuis cette suggestion. Phase 4 (issue 192) : le réglage durable et l'espacement, sans notification. Phase 5 (issue 193) : « Mes petites manies », le mois dans Moi. Phase 6 (issue 194) : « À deux pas », dans Explorer après « Autour de moi », sans notification. Toutes sont décrites plus bas.

Depuis le 30/12/2026, la suggestion fait aussi la une de l'Accueil, sur le site et dans l'app, avec « Un peu différent » et « Surprends-moi ». Même moteur, mêmes réglages, même mise en silence : l'ordre des unes est dans `src/lib/une.ts`. Le bloc d'Explorer reste.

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

Explorer les passe depuis la phase 4, lus dans un cookie de l'appareil (voir « Réglage et fréquence »). Les garder sur le compte demanderait une migration, donc l'accord de Quentin.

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
- **Mesure** : aucun événement d'audience, ni à l'affichage ni au clic. Depuis la phase 4, deux signaux règlent l'espacement, dans un cookie de l'appareil seulement.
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

## Réglage et fréquence (phase 4)

Tout vit dans un cookie de l'appareil, `wc_dhab_prefs` (un an, illisible par les scripts) : rien en base, aucune migration, aucune mesure. Il porte l'identifiant du membre : après un changement de compte, le réglage du précédent ne s'applique pas.

| Réglage | Où | Effet |
|---|---|---|
| Suggestions « Comme d'hab ? » | Moi, Paramètres, Préférences | éteint : plus rien dans Explorer, dès l'enregistrement. Rallumé : elles reviennent tout de suite, sauf le jour d'un « Masquer pour aujourd'hui » |
| Repartir de zéro | Moi, Paramètres, carte « Comme d'hab ? » | seuls les passages des jours suivants comptent (`since`). Le passeport ne bouge pas. « Annuler la remise à zéro » rend les passages d'avant |
| Masquer pour aujourd'hui | dans le bloc (phase 2) | inchangé |

**Espacement.** Vue `IGNORED_MAX` = 3 jours sans geste, la suggestion se tait les `QUIET_DAYS` = 7 jours suivants, puis revient et le compte repart. Les trois jours n'ont pas à se suivre. Le troisième jour, elle reste à l'écran jusqu'au soir.

| Signal | Ce qu'on observe vraiment |
|---|---|
| Vue | le bloc est à l'écran dans Explorer, une fois par jour (`action=vue`). Une liste lue d'avance par le routeur ou un onglet en arrière-plan ne comptent pas. On ne sait pas si le membre l'a regardée |
| Geste | une envie choisie, la fiche ouverte ou « Y aller » (`action=touche`) : le compte repart de zéro et le silence prévu est levé |
| Masquer pour aujourd'hui | ni l'un ni l'autre : le jour reste compté comme vu sans geste |
| Tampon | silence de deux heures (`PAUSE`), comme avant |

Ces deux signaux ne périment pas les écrans gardés par le routeur (`locals.silent`, `src/middleware.ts`) : ils ne changent rien de ce qu'une page montre ce jour-là.

**Pas de notification système, par choix.** L'issue demande de rester dans Explorer si le plafond, le silence ou l'ouverture ne sont pas garantis. Sur iPhone, une notification locale est écrite d'avance et aucun code à nous ne tourne quand elle sonne (`docs/notifications.md`) : impossible de vérifier que le café est ouvert, ni de la retenir après un tampon posé depuis un autre appareil. Il n'y a donc ni autorisation demandée, ni alerte en attente à annuler, et les rappels déjà demandés (week-end, pause café, fin des bons, proximité) ne sont pas touchés. Le plafond prévu pour une future alerte (deux sur sept jours glissants, jamais deux jours de suite, commun avec la phase 6) reste à coder avec elle, et demandera un accord séparé si elle exige une autorisation nouvelle.

**Limites.** Le réglage ne suit pas le membre d'un appareil à l'autre, et s'efface avec les cookies. Hors ligne, un signal perdu n'est pas renvoyé : la suggestion peut se taire un jour plus tard. Deux appareils comptent chacun de leur côté.

Tests : `tests/unit/comme-dhab-reglage.test.ts` (une semaine simulée, changement de jour, changement de compte, cookie abîmé), `tests/e2e/comme-dhab.spec.ts` (Paramètres, réouverture, trois mardis). Retour arrière : retirer le bloc de `parametres.astro` et `dhabPrefs` d'`explore.astro` ; un cookie resté sur un appareil n'est plus lu.

## Mes petites manies (phase 5)

Le mois du membre, d'après son passeport : `src/domain/manies.ts` (calcul pur et lecture du journal), page privée `/fr/passport/mois/` (`?m=AAAA-MM` pour un mois passé), une ligne dans Moi, Aperçu. Le moteur de suggestions n'est pas touché.

| Ce qui s'affiche | Règle |
|---|---|
| Passages, cafés différents, nouveaux cafés | tous les passages datés du mois (tampons, visites notées, souvenirs datés au jour ou au mois). Un souvenir sans date n'est d'aucun mois. « Nouveau » : pas dans le passeport avant ce mois |
| Ta boisson du mois | au moins `MIN` = 3 boissons notées dans le mois, et une seule en tête. « Autre » ne nomme rien |
| Ton quartier | au moins 3 passages datés au jour, un seul quartier en tête |
| Ton créneau | au moins 3 tampons confirmés sur place le jour même (les seuls qui ont une heure vraie), un seul créneau en tête : matin avant 12 h, midi, après-midi dès 14 h, soir dès 18 h, heure de Bruxelles |

- **Dénominateur toujours dit** : « 4 de tes 6 boissons notées, soit 67 % ». Une égalité en tête ou trop peu de données : pas de ligne, jamais une manie inventée.
- **Mois** : celui en cours par défaut (« Jusqu'à aujourd'hui »), les liens ne mènent qu'aux mois qui ont des passages. Un mois futur ou mal écrit retombe sur le mois en cours. Dans Moi, la ligne montre le dernier mois qui a des passages.
- **Privé** : page réservée au membre, `private, no-store`, `noindex`. Rien n'est ajouté au profil public, rien n'est écrit en base, aucun événement d'audience, aucune position.
- **Partage** : volontaire. Un texte proposé (passages, cafés, nouveaux, boisson), que le membre relit et modifie dans un champ avant de toucher « Partager » (ou « Copier le texte » sans Web Share). Il ne contient par défaut ni café, ni adresse, ni quartier, ni créneau, ni nom. Seuls ce texte et l'adresse du site partent.
- **Réglage** : Moi, Paramètres, Préférences, « Mes petites manies ». Éteint : plus de ligne dans Moi, la page dit qu'elles sont désactivées. Cookie `wc_manies` de l'appareil (un an, illisible par les scripts, lié au membre), à part de celui des suggestions : l'un ne change pas l'autre. « Repartir de zéro » ne concerne que les suggestions, pas le mois.
- Tests : `tests/unit/manies.test.ts` (mois vide, données manquantes, égalités, changement d'année, texte du partage), `tests/e2e/manies.spec.ts` (Chromium et WebKit), `tests/e2e/app-mode.spec.ts`.
- **Limite** : le réglage ne suit pas le membre d'un appareil à l'autre. Un seul réglage par appareil : si un autre compte y enregistre ses préférences, celui du premier est oublié (comme pour les suggestions). Pas d'image à partager, seulement un texte.

Retour arrière : retirer la ligne `data-manies-row` de `profil.astro`, l'interrupteur de `parametres.astro` et la page `passport/mois.astro`.

## À deux pas (phase 6)

Après « Autour de moi » dans Explorer, une ligne sous les boutons : « À deux pas, à 120 m : Nom. Tu as un bon à y utiliser. Voir mes bons », ou « …, dans tes adresses à visiter. ». Une adresse au plus. `src/lib/pres.ts` (choix pur), `explore.astro` (liste et affichage).

| Règle | Valeur |
|---|---|
| Qui | un membre. Ses adresses « À visiter » et les cafés où il a un bon à utiliser, parmi les cafés publiés |
| Rayon | `PRES_RADIUS_M` = 300 m à vol d'oiseau |
| Ouverture | « ouvert pour sûr », comme la suggestion : horaires inconnus, férié sans annonce ou fermeture dans la demi-heure, rien |
| Bon | à utiliser et pas expiré. Un bon passe avant une adresse à visiter, puis la plus proche |
| Position | celle que « Autour de moi » lit déjà, au clic. Aucune lecture de plus, aucune autorisation nouvelle, rien n'est envoyé ni gardé |
| Durée | `PRES_FRESH_MS` = 5 minutes après la lecture, puis la ligne s'en va : la position n'est plus « ici » |

- **Revérifié** chaque minute (heure, fin du bon) et au retour sur la liste : le routeur y reporte la liste que le serveur donne à ce moment-là (`sync`, `src/scripts/router.ts`), donc un bon utilisé ou une adresse retirée entre-temps ne sont plus signalés.
- **Le serveur ne sait pas où est le membre** : il envoie la liste entière (nom, lien, coordonnées publiques du café, horaires, fin du bon) dans la page d'un membre, en `private, no-store`. Le téléphone choisit seul. Un invité ne reçoit rien : sa page reste la même pour tous.
- **Réglage** : Moi, Paramètres, Préférences, « À deux pas ». Éteint : le serveur n'envoie plus aucune adresse. Cookie `wc_pres` de l'appareil (un an, illisible par les scripts, lié au membre), à part des deux autres.
- **Pas de notification système, par choix**, pour la même raison qu'en phase 4 : sur iPhone, aucun code à nous ne tourne quand une alerte de zone sonne (`docs/notifications.md`). Ni l'ouverture, ni la validité du bon, ni son usage ne pourraient être vérifiés à cet instant ; l'issue demande alors de réserver ces suggestions à l'app active. Il n'y a donc ni zone surveillée à retirer, ni texte sur l'écran verrouillé, ni plafond à compter : le plafond de deux alertes sur sept jours reste à coder avec une future alerte, qui demanderait du code natif, un build et un accord séparé. L'alerte de proximité existante (« Arrête-toi pour un café ») n'est pas touchée.
- **Mesure** : aucun événement, ni à l'affichage ni au clic.
- **Limites** : la distance est à vol d'oiseau, sur une position qui peut être approximative (le navigateur peut rendre une position vieille de 5 minutes). Un bon à code comptoir utilisé sans que le membre l'ait déclaré reste signalé. Le réglage ne suit pas le membre d'un appareil à l'autre. Non vérifié sur un vrai iPhone.
- Tests : `tests/unit/pres.test.ts` (rayon, ouverture, férié, bon expiré, réglage, changement de compte), `tests/e2e/pres.spec.ts` (Chromium et WebKit), `tests/e2e/app-mode.spec.ts`.

Retour arrière : retirer le paragraphe `data-pres` d'`explore.astro` et l'interrupteur de `parametres.astro` ; un cookie resté sur un appareil n'est plus lu.

## Limites

- Le moteur d'habitudes ne lit aucune position : ni GPS, ni distance, ni « au plus proche ». Une découverte se départage dans l'ordre du guide. Seule « À deux pas » (phase 6) compare une position, sur l'appareil.
- Tout est à l'heure de Bruxelles, comme le statut d'ouverture.
- Une seule ville à la fois : la liste des cafés passée au moteur est celle d'une ville.
- Le moteur ne doit jamais tourner dans une page mise en cache pour tous : son résultat dépend du membre.
- Le résultat ne va ni dans la mesure d'audience ni dans un journal.
- Tests : `tests/unit/habitudes.test.ts`, sur des données fictives.
- Une boisson autre que le matcha ou le café filtre n'explique jamais « Un peu différent » : la liste d'Explorer ne charge pas la carte relevée des cafés.
