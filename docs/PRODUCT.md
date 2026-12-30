# Le produit

Ce qui est décrit ici existe dans le code de `main`. Ce qui est en ligne en ce moment : `node scripts/sync.mjs`. Les chantiers : `docs/PROJECT-STATUS.md`.

## Vision

Aider quelqu'un à trouver un bon café, ville par ville, puis lui donner envie d'y retourner et d'en découvrir d'autres. Première ville : Liège. Le guide est ouvert à tous. Le compte sert au passeport. L'app ressemble à une vraie app, tout en restant le site.

## Disponible

| Domaine | Contenu |
|---|---|
| Accueil | une une qui change selon le membre et le moment : arrivée dans une ville, visite du jour, habitude, sinon une adresse du jour ; puis un seul rappel (bon, sticker à portée ou premier tampon), une sélection et un quartier. Une ville choisie vaut partout |
| Trouver | Explorer (recherche, filtres, quartiers), carte, fiches (photos, horaires, prix, avis), pages ville, quartier et thème, « Autour de moi », café au hasard, « À visiter » |
| Passeport | visites notées, tampons confirmés sur place par la position, visites passées, journal, planche de stickers, bilan de l'année, document à imprimer ou partager |
| Jeu | woffees, stickers, stickers mystère, quête de la semaine, série avec joker, Couronne du comptoir, classement, amis, Coffee Tour par quartier |
| Boutique | stickers à échanger, offres de cafés partenaires, « Mes bons » avec code à usage unique, validé par le gérant, ou code comptoir que le membre déclare utilisé lui-même (depuis le bon, ou dans le ticket d'un tampon) |
| Contribuer | les Éclaireurs : un membre propose, Quentin tranche (`docs/eclaireurs.md`) |
| Cafés | revendication d'une fiche, espace gérant (horaires, réponses aux avis, bons) |
| Gestion | page réservée à l'administrateur : propositions des Éclaireurs et sélections de l'Accueil (brouillon, programmation, mise en avant) |
| Compte | lien ou code par e-mail, Google, Apple ; export et suppression ; profil public ou privé |
| App iPhone | widgets, stickers dans iMessage, Coffee Tour en direct, rappels et alertes de proximité facultatifs, guide de première ouverture |

Langue publiée : le français. Notifications : créées par le téléphone, jamais envoyées par un serveur (`docs/notifications.md`). Mesure d'audience : seulement avec accord (`docs/mesure-audience.md`).

## Mis de côté ou abandonné

| Sujet | État |
|---|---|
| Scanner de QR | prêt, éteint (`SCANNER`). Un QR imprimé ouvre toujours sa fiche |
| Back-office complet | abandonné le 24/12/2026 : gestion en discutant, page Gestion pour l'urgence |
| Compter une marque à plusieurs adresses comme un seul café | refusé le 21/12/2026 |
| Nombre d'or appliqué partout | refusé le 24/12/2026 : harmonisation, pas de formule |
| Serveur MCP | étudié, pas développé |
| Campagnes commerciales par notification | conception seulement |
| Listes à partager, kit partenaire, saisons éditoriales | idées : `docs/feuille-de-route-v2.md` |

## Règles du jeu

Les montants font foi dans `src/domain/woffees.ts`, les stickers dans `src/domain/badges.ts`, les prix dans `src/domain/shop.ts`. **Toute modification demande l'accord de Quentin.**

| Geste | Woffees |
|---|---|
| Premier tampon confirmé dans un café | 30 |
| Autre tampon confirmé dans ce café, un autre jour | 10 |
| Visite notée ou souvenir, une fois par café | 5 |
| Premier avis sur un café | 15 |
| Sticker obtenu, sauf bienvenue et Éclaireurs | 50 |
| Première Couronne du comptoir d'un café | 20 |
| Série de 4, 8 et 12 semaines | 30 par palier |
| Quête de la semaine | 20 |

- Un tampon est confirmé à 150 m au plus du café, le jour même.
- Le solde est la somme d'un journal où l'on ajoute sans effacer. Rien ne se paie deux fois.
- Boutique : stickers à 60, 90 ou 120 woffees. Série du mois (premium) : de 75 à 300 woffees, 999 pour la pièce d'apparat. Trois pièces d'une série peuvent se suivre (Solo, puis Doppio, puis Turbo) : chacune se paie à part et reste acquise. Purement décoratifs : ni rang, ni couronne, ni gain. Une série reste en vente après la suivante. Le prix d'une offre est fixé avec le café.
- Contribuer ne rapporte aucun woffee et n'a aucun effet sur le classement.
- Un acquis ne se retire jamais : sticker, woffee, visite, avis, bon, favori. Un café fermé reste dans le passeport.
- Chaque adresse compte comme un café. Le regroupement est seulement visuel.
- Les conditions des stickers mystère ne s'écrivent nulle part en public.
