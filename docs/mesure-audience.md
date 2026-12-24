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
