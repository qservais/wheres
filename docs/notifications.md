# Notifications : proximité, et préparation des offres partenaires

État au 24 décembre 2026. Partie 1 : codée. Partie 2 : conception seulement, aucune campagne ne peut partir.

## 1. Proximité (iPhone)

### Comment ça marche
L'app confie des zones à iOS (`UNLocationNotificationTrigger`). iOS les surveille et affiche la notification lui-même, app fermée ou téléphone verrouillé, avec la seule autorisation « Lorsque l'app est active ». La position ne quitte pas le téléphone.

Contrepartie, qui explique toutes les limites ci-dessous : **aucun code à nous ne tourne au moment de sonner**. Le texte est écrit à l'avance ; ni l'heure, ni le stock, ni le nombre de notifications déjà reçues ne peuvent être vérifiés à cet instant.

### Ce que l'audit a trouvé
| Constat | Correction |
|---|---|
| Écart de 500 m et rayon de 150 m : en partant du centre, 11 cafés couverts sur les 32 de Liège aux horaires connus | Rayon 200 m, écart 400 m : 20 sur 32. Les zones ne se chevauchent pas |
| Refus d'iOS ignorés | Comptés, affichés dans Paramètres |
| Réarmement une fois par jour, et seulement au chargement complet : une app gardée en mémoire ne se réactualisait plus | À l'ouverture et au retour dans l'app (une fois par quart d'heure au plus), après une visite confirmée, au changement de compte |
| Le même café pouvait sonner chaque jour | Un café qui a sonné se tait 7 jours, et les autres à moins de 1 km aussi, dès la réouverture de l'app |
| Cafés déjà visités, ou fermés, signalés | Écartés : il faut qu'ils soient ouverts au moment d'armer, et encore une heure après (02/01/2027, RT-42-02 ; avant, « ouvre dans les 24 heures » suffisait). Horaires inconnus : écartés aussi |
| Autorisation retirée : interrupteur éteint sans explication | Le choix est gardé, Paramètres dit ce qui bloque, la surveillance reprend seule |

**Pourquoi pas 31 cafés sur 32 ?** Un écart de 300 m y arrive, mais fait sonner 3 à 4 fois sur 2 km de marche. À 400 m, c'est 1 à 3. La règle « pas de spam » passe avant la couverture, et la sélection tourne : visités et déjà signalés laissent leur place.

### Messages
1. « Plus qu'un café pour « Outremeuse » » : quartier ou thème entamé, trois cafés restants au plus. Seul message avec un son.
2. « Un café à découvrir » : jamais visité, ou sans compte. Sans son. L'heure du passage est inconnue : le message invite à regarder, pas à s'arrêter.

Les stickers secrets n'apparaissent jamais.

### Jours fériés
Un férié belge des 30 jours à venir, sans annonce du café un jour où il ouvre d'habitude : `/api/cafes.json` l'envoie à l'app comme une date sans ouverture (`appTimes`, `src/domain/cafes.ts`, champ `unconfirmed`). Sans nouveau build, l'app n'y compte aucune ouverture ce jour-là ni la nuit qui suit : le widget ne le montre pas « ouvert » (après 11 h, sans autre café ouvert, il dit « On se retrouve demain ? »), le Coffee Tour passe au café suivant, et aucune alerte n'est armée pour lui ce jour-là. Le web continue d'afficher « Horaires à confirmer ». Une date annoncée par le café fait foi, ouverture comme fermeture.

### Limites qui restent
- Une zone armée la veille d'un férié reste armée tant que l'app n'est pas rouverte : le texte reste neutre (« Touche pour voir ses horaires »).
- Un café ouvert au moment d'armer peut être signalé plus tard, une fois fermé. Sur les horaires des cafés de test, pour un passage en moyenne trois heures après l'ouverture de l'app : 16 % d'alertes vers un café fermé, contre 38 % avec l'ancienne règle, et une alerte utile sur huit perdue.
- App ouverte tard le soir : rien n'est ouvert, donc rien n'est armé jusqu'à la prochaine ouverture de l'app.
- Tant que l'app n'est pas rouverte, chaque zone peut sonner une fois : 20 au plus en tout, jamais deux fois la même.
- iOS prévient en 3 à 5 minutes en moyenne, avec du réseau (documentation Apple). Un passage rapide peut être manqué.

Lever les trois premières demande l'autorisation « Toujours » : iOS réveillerait l'app, qui vérifierait l'heure et la fréquence avant de sonner. **Avis : pas maintenant.** La demande fait peur, Apple la questionne à la validation, et le gain ne se justifie que si les essais réels montrent trop de cafés fermés.

### Batterie
iOS surveille les zones lui-même. L'app ne garde pas le GPS allumé : une position à 100 m près, une fois par quart d'heure au plus, seulement quand on l'ouvre. Consommation attendue faible, **pas mesurée** : voir l'essai réel.

### Android
Faisable, pas fait. 100 zones au lieu de 20, et notre code tourne au moment du passage : l'heure, la fréquence et le stock seraient vérifiables. En échange : autorisation « Toujours » (`ACCESS_BACKGROUND_LOCATION`), déclaration à Google, zones à reposer après chaque redémarrage, délai de 2 à 3 minutes. À faire après l'ouverture du compte Google Play. « Tester mes notifications » y fonctionne déjà.

### Ce qui est vérifié, et comment
| | Automatique | Vrai iPhone |
|---|---|---|
| Choix des cafés, exclusions, textes | `mobile/scripts/proximite-test.swift` | |
| Données du passeport | `tests/integration/proximite.test.ts` | |
| Réarmement, compte, panne, diagnostic | `tests/unit/native.test.ts`, `tests/e2e/app-mode.spec.ts` | |
| Compilation | `mobile.yml` | |
| Autorisations, écran verrouillé, lien au toucher | | **À faire** |
| Passage réel près d'un café, app fermée | | **À faire** |
| Batterie sur 3 jours | | **À faire** |

Essai dans le simulateur (iPhone 18 Pro, iOS 27.3, 24/12/2026), avec le code natif de l'app et une page de banc à la place du site :

- Autorisations demandées dans l'ordre, 10 zones gardées par iOS, 0 refusée, le café qui complète un quartier en tête.
- Notification de test reçue écran verrouillé et app fermée ; « Ouvrir » démarre l'app et lui transmet le lien.
- **Passage devant un café : non prouvé.** Aucune notification en simulant le trajet. Une app témoin de quarante lignes, sans notre code, reçoit `kCLErrorDomain 5` (surveillance de zone impossible) au même endroit : ce simulateur ne sait pas tester ce point. Seul un vrai iPhone le peut.

Essai réel :
1. Moi, Paramètres : activer « Arrête-toi pour un café ». Le diagnostic doit lister des cafés.
2. « Tester mes notifications », verrouiller, attendre 10 secondes, toucher : la fiche du café s'ouvre.
3. Fermer l'app en la balayant, partir à plus de 500 m d'un café listé, y revenir à pied, rester 5 minutes.
4. Rouvrir l'app : ce café doit avoir quitté la liste, « déjà signalé cette semaine ».
5. Après 3 jours : Réglages, Batterie, Where's Coffee?.

## 2. Offres des cafés partenaires (conception)

### Ce que je change à l'idée de départ
- **Ne pas commencer par la notification.** Une offre se montre d'abord dans l'app : fiche du café, carte, boutique. C'est mesurable, sans autorisation, et ça dit si les offres intéressent avant de déranger quelqu'un.
- **Sur iPhone, une offre de proximité peut mentir** : stock épuisé ou offre terminée depuis le dernier armement. Donc : pas de stock ni de prix dans le texte, fin de campagne à plus de 48 h au moment d'armer, et la page de l'offre fait foi.
- **Les offres ne prennent pas la place des découvertes** : 3 zones sur 20 au plus, une offre par semaine au plus et par téléphone.
- **Vendre une période, pas des notifications.** iOS ne dit pas combien de notifications locales ont été affichées : un prix à l'affichage serait invérifiable. Un forfait par semaine et par café l'est.
- **Payer n'achète que la mention « Offre partenaire »**, jamais une place dans le classement, les filtres ou les stickers.

### Trois consentements
| Type | Défaut | Où il vit |
|---|---|---|
| Rappels (week-end ; pause café du jour, 10 h, 14 jours programmés d'avance) | coupés | téléphone, existe |
| Fin de mes bons (3 jours avant le dernier jour, 11 h, une fois par bon, regroupés s'ils finissent le même jour) | coupé | téléphone, existe. Un bon utilisé depuis la dernière ouverture de l'app, ou encodé à la caisse du café (code comptoir, usage jamais constaté), peut encore sonner : le texte demande « Pas encore utilisé ? » |
| Découverte (proximité) | coupé | téléphone, existe |
| Offres partenaires | coupé, demandé à part, jamais groupé | compte : date, version du texte, retrait. Il faut pouvoir le prouver |

L'interrupteur « Offres » n'est pas affiché tant qu'aucune campagne n'existe. Texte et base légale à faire relire avant l'ouverture.

### Données à ajouter le moment venu
- `campaigns` : offre (`offers.id`, qui fixe le café), auteur, message, début, fin, état (`proposée`, `validée`, `refusée`, `en pause`, `terminée`), décision, motif.
- `redemptions.campaign_id`, facultatif : relie un échange à la campagne.
- `campaign_days` : ouvertures par jour, en compteur, sans membre.
- `consents` : membre, type, version du texte, accordé, retiré.

Dates, stock, prix et code restent dans `offers` : une seule vérité. Migration additive, à écrire avec la première campagne.

### Parcours
1. Le gérant choisit une de ses offres, écrit un message (90 caractères), choisit ses dates. Même droit que l'espace commerçant (`business_managers`).
2. L'administrateur valide ou refuse avec un motif, comme les demandes de modification (`edit_requests`, journal `audit_log`). Modifier un message validé le renvoie en validation.
3. Le téléphone télécharge **toutes** les campagnes actives, identiques pour tout le monde, et choisit seul. Le serveur ne sait pas qui est près de quoi.
4. Le toucher ouvre l'offre avec `?c=<campagne>`.

### Fréquence et doublons
Sur le téléphone : une offre par semaine, jamais deux fois la même campagne, silence de 1 km commun avec les découvertes, rien pour une offre déjà échangée.

### Statistiques du commerçant
Ouvertures, échanges, bons utilisés. Jamais de nom, de position ni d'horaire individuel, et rien d'affiché sous 10 personnes. Avec un code comptoir, l'utilisation n'est pas mesurable : c'est à dire au café.

### Ordre conseillé
1. Essai réel de la proximité (partie 1).
2. Offre mise en avant dans l'app, avec un ou deux cafés volontaires.
3. Proposition et validation de campagne.
4. Consentement et notification d'offre.
5. Forfait payant, si les chiffres le justifient.
