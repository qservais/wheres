# Mesure d'audience

Google Analytics 4 (`G-8TTJ48MKD6`), chargé par Google Tag Manager (`GTM-MHTBQ5JL`), pour le site et l'app, qui affiche le site.

## Règles
- Opt-in : avant « Accepter », ni script Google, ni cookie, ni requête. Le choix (`wc:mesure`) est reposé après six mois. Il se change dans Confidentialité, et refuser après coup efface les cookies.
- Rien de personnel : `cleanUrl()` retire recherche, jetons, retours de connexion et pseudos. Pas d'identifiant de membre, seulement `member` (oui, non).
- Les mesures améliorées de GA4 sont coupées exprès : elles compteraient deux fois les écrans du routeur et enverraient le texte cherché.
- Pas de Google Signals ni de publicité. Un usage publicitaire demanderait une autre question au visiteur.

## Événements (`src/scripts/analytics.ts`)
`page_view`, `login`, `cafe_visit` (`method` : sur_place, notee), `sticker_earned` et `like` (`item`), `favorite_add`, `review`, `directions` (`method` : l'app choisie), `share`, `shop_redeem`, `tour_start`, `alerts_on`.
Chacun porte `page_type`, `city` et `cafe` quand ils existent. Propriétés d'utilisateur : `platform` (web, ios, android) et `member`.

## Réglages faits chez Google (hors du dépôt)
- Balise du flux (Analytics, Flux de données, Configurer les paramètres de la balise ; conteneur `GTM-MD58DDWL`) : « Ignorer les instances en double de la configuration » décoché, sinon nos réglages sont ignorés et chaque ouverture compte une page de trop avec l'adresse complète. `send_page_view` à `false`. Données fournies par les utilisateurs coupées : cette option cherche les e-mails dans la page. Cookies : six mois depuis la première visite.
- Propriété : conservation 14 mois sans remise à zéro, sept dimensions (`page_type`, `city`, `cafe`, `method`, `item`, `platform`, `member`), événements clés `cafe_visit`, `login`, `review`, `directions`.

## Ajouter un événement
1. `track('nom', { … })` au moment où l'action a réussi.
2. Son nom dans le déclencheur « Événements du site » de Tag Manager, puis publier. `docs/tag-manager.json` est la configuration de départ, à réimporter en cas de perte.

## Installations de l'app
App Store Connect, Analytics : téléchargements, sources, désinstallations, sans SDK. Firebase n'est pas installé.

## Retour à 14 jours (point de départ du plan B)
La question : après un premier tampon, revient-on tamponner un autre jour ? Le chiffre sort de la base, en agrégat, dans le rapport du lundi et dans `npx tsx scripts/ops/member-report.ts --env prod` (`retour14Jours`, calculé par `retour14` dans `scripts/ops/behaviours.ts`). Aucun suivi n'est ajouté.

- **Dénominateur** : les membres dont le premier tampon a 14 jours complets de recul (J+14 est passé).
- **Numérateur** : ceux qui ont un autre tampon un jour différent, de J+1 à J+14 inclus. Un membre compte une fois, même revenu trois fois.
- **Ne comptent pas** : une visite notée, un deuxième tampon le même jour, un retour à J+15.
- Deux lectures : depuis le début, et les premiers tampons des 28 derniers jours mesurables. Pour juger un changement, comparer deux cohortes de 28 jours, l'une avant et l'autre après sa mise en ligne, en notant la date du rapport et celle de la mise en ligne.
- Sans premier tampon assez ancien, le rapport écrit « non mesurable » et la date à laquelle regarder à nouveau. Un groupe de moins de cinq membres, ou son complément, est masqué. La lecture des 28 jours l'est aussi quand la soustraire du total désignerait un petit groupe. Limite connue, comme pour les autres chiffres du rapport : deux rapports successifs peuvent différer d'un seul membre, raison de plus pour les garder privés.

Exemple inventé, rapport du 24/12 : onze membres ont un premier tampon au plus tard le 09/12. Six ont tamponné un autre jour dans les 14 jours : « 6 sur 11 (55 %) ». Un douzième, premier tampon le 10/12 et retour le 11/12, n'est pas compté : son J+14 tombe le 24/12, pas encore terminé.

Ce que ce chiffre ne dit pas :
- Les clics « Y aller » (`directions` dans GA4) restent un indicateur à part. Un clic ne prouve pas une visite, et seuls les visiteurs qui ont accepté la mesure sont comptés.
- Les tampons viennent du passeport, pas de la mesure d'audience : refuser la mesure n'y change rien et n'envoie toujours rien à Google. On ne rapproche jamais les deux sources.
- Pas mesurable sans autorisation de plus : le retour d'un visiteur sans compte, une visite sans tampon, le lien entre un clic d'itinéraire et un passage.

Les résultats réels restent hors du dépôt, des issues et des PR. Un chiffre absent ne retarde pas une correction.
