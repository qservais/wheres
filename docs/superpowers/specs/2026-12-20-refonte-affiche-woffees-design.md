# Where's Coffee? — refonte « L'affiche » et woffees

Date : 20 décembre 2026. Complète `2026-12-20-wheres-coffee-v1-design.md`.

## Pourquoi

Quentin trouve le site trop simple, trop « IA » et pas assez dynamique. Il veut un vrai média du café, pas un site d'info, avec une gamification plus poussée : monnaie, profil, classement, et plus tard une boutique d'offres des cafés.

## Décisions de Quentin (modal du 20/12)

- Direction visuelle : **C · L'affiche**. Typo condensée géante, grille stricte à filets fins, photos plein cadre. Références : [Minifundi](https://www.lapa.ninja/post/minifundi/) et [UnD NY](https://www.lapa.ninja/post/und-ny/).
- Monnaie : **woffees**.
- Classement : seules les **visites confirmées sur place** (à moins de 150 m) comptent. Une visite déclarée reçoit un message chaleureux, par exemple : « Bien joué ! Repassez sur place pour qu'elle compte au classement. »
- Profil : **privé par défaut, public au choix**. Seuls les profils publics apparaissent au classement. Notes et photos de visite restent toujours privées.
- **Like d'un café sans compte.**
- Boutique d'échange : les cafés y proposeront plus tard des offres contre des woffees.
- Aucune admin : tout se gère par les scripts `scripts/ops/*`, que lance Claude.
- Aucun texte « développeur » visible : pas de dates de consultation, de « selon X », de mention de méthode ou de vie privée hors des pages légales. Les sources sont repliées en bas des fiches.

## Design « L'affiche »

- Typo : Anton (titres, capitales, très grands corps) + Inter (texte). Fraunces sort du site public, le logo 6C reste tel quel.
- Couleurs : papier `#EFEAE0`, encre `#141410`, orange `#D45C1B` pour les actions, vert forêt `#143D25` pour la marque et le passeport. Contraste AA partout ; l'orange ne porte que du texte encre ou du grand texte.
- Grille : filets de 1 px couleur encre, cellules carrées, photos plein cadre sans coins arrondis. Mobile d'abord, de 360 à 430 px de large.
- Dynamique : transitions entre pages (View Transitions), apparitions au défilement, bandeau défilant des cafés, états appuyé et survol nets, explosion de cœurs au like, tampon animé à la visite. Tout respecte `prefers-reduced-motion`.
- La photo d'abord : chaque fiche et chaque carte s'ouvrent sur la photo du café (`cafe_media`). Sans photo, un aplat typographique (nom du café en Anton sur couleur), jamais une image vide.
- Badges stylisés dans le même langage : tampons d'affiche en SVG, une couleur par famille.

## Woffees

Le solde est la somme d'un journal en ajout seul, la table `woffee_ledger`.

| Événement | Woffees |
|---|---|
| Première visite confirmée d'un café | +30 |
| Nouvelle visite confirmée du même café, un autre jour | +10 |
| Visite déclarée (non confirmée) | +5 |
| Badge obtenu | +50 |
| Échange d'une offre | − coût de l'offre |
| Suppression d'une visite | annule ses woffees |

Ces montants sont une proposition de Claude, réglables dans une seule constante. Une visite rapporte au plus une fois par café et par jour. Un like ne rapporte rien, pour éviter la triche.

## Like sans compte

- Table `cafe_likes(cafe_id, voter, created_at)`, une ligne par votant. `voter` vaut `u:<userId>` pour un membre connecté, sinon `a:<hash>` d'un identifiant aléatoire stocké dans un cookie httpOnly d'un an, posé seulement au clic.
- Le like est un interrupteur (aimer / ne plus aimer). Le compteur s'affiche sur la fiche et les cartes. Limite de débit par IP.
- La politique de confidentialité mentionne ce cookie.

## Profil public et classement

- `user.handle` (pseudo unique, 3 à 24 caractères, minuscules, chiffres et tirets) et `user.profile_public` (faux par défaut), réglables sur la page profil.
- Profil public `/fr/membres/{handle}/` : pseudo, nombre de cafés confirmés, villes complétées, badges, tampons (noms des cafés, sans date). Profil privé : réponse 404.
- Classement `/fr/classement/`, au global et par ville : rang par nombre de cafés distincts confirmés, puis par woffees. Une ligne « Vous » s'affiche pour le membre connecté, même si son profil est privé, avec une invitation à le rendre public.

## Boutique

- Tables `offers` (café, titre, description, coût en woffees, stock, dates, statut) et `redemptions` (offre, membre, code court, date de création, date d'utilisation).
- Page `/fr/boutique/` : les offres actives. Sans offre, elle explique le principe (« Les cafés partenaires arrivent ») et affiche le solde du membre.
- Échange : le membre dépense ses woffees et reçoit un code à montrer au comptoir. Le gérant valide le code dans son espace propriétaire. Un code ne sert qu'une fois.
- Les offres sont créées par le script ops `create-offer`, sans admin.

## Hors périmètre

Paiement réel, offres créées par les cafés eux-mêmes, notifications push, commentaires publics.
