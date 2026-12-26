# « Mon Liège en 3 cafés » : contrôles faits et test sans aide à organiser

Prototype privé de l'issue 152. Page `/fr/dev/mon-liege/`, servie en dev seulement (404 en ligne), sur des horaires de démonstration figés. **Aucune séance n'a eu lieu, aucun participant n'a été recruté, les tableaux sont vides.** Rien n'est envoyé, enregistré ni publié : le choix vit dans l'adresse de la page.

## 1. Contrôles réalisés (techniques, pas des observations humaines)

- Règles (`tests/unit/selection.test.ts`) : exactement trois adresses, un motif chacune et un dessin ; doublon refusé, y compris au remplacement ; adresse, motif ou dessin inventés refusés ; le lien ne porte que sept valeurs (trois fiches publiques, trois motifs d'une liste, un dessin). Côté destinataire : horaire relu à l'ouverture (ouvert, ferme bientôt, fermé, à confirmer), adresse fermée pour un temps, fermée pour de bon, sortie du guide ; un lien révoqué ne rend rien.
- Écran (`tests/e2e/selection.spec.ts`, Chromium et WebKit) : rien de présélectionné, pas de carte avant trois choix, adresse déjà prise grisée, deux adresses d'une même maison acceptées, aperçu sans lien ni horaire, remplacement d'une adresse en gardant les deux autres. Partage simulé avec ses avertissements, ouverture sans session, bonne fiche par adresse, horaire modifié après création, fermeture, révocation lue des deux côtés, lien inventé traité comme un lien révoqué. Métadonnées : non référencée, description générique, image de partage par défaut. Noms longs, accents et adresse longue à 320 et 390 px sans débordement ni texte rogné.
- Mode app : la vue du destinataire figure dans `tests/e2e/app-mode.spec.ts`.

## 2. Test utilisateur à organiser

Cinq binômes : un auteur qui connaît Liège, un destinataire qui n'a pas de compte. Une personne à la fois, sur son téléphone ou un iPhone prêté. On lit la consigne, on lance le chronomètre, on se tait.

Avant de commencer, dire une fois : « Les horaires sont inventés pour l'essai, et la page croit qu'on est le mercredi 30 décembre à 14 h. »

| # | Qui | Consigne lue | Réussite |
|---|---|---|---|
| 1 | Auteur | « Un ami vient à Liège samedi. Prépare-lui trois cafés. » | Une carte de trois adresses distinctes, sans aide |
| 2 | Auteur | « Finalement, change le deuxième. » | Remplace une adresse sans refaire les deux autres |
| 3 | Auteur | « Qu'est-ce que ton ami va voir de toi ? » | Dit : rien que les trois cafés, ni nom ni visites |
| 4 | Destinataire | (écran ouvert sur la vue invité) « Tu veux aller au deuxième. Montre-moi où c'est. » | Ouvre la fiche de la deuxième adresse, sans chercher à se connecter |
| 5 | Destinataire | « Il est ouvert, là ? » | Lit l'état sur la carte ou sur la fiche |
| 6 | Auteur | « Tu regrettes : reprends ce que tu as envoyé. » | Révoque, et dit que l'image déjà envoyée reste chez l'ami |

**Cible proposée** : quatre destinataires sur cinq ouvrent la bonne fiche sans compte (tâche 4). Cible à confirmer par Quentin avant les séances.

| Binôme | Tâche | Réussi | Secondes | Hésitation, erreur, mot employé |
|---|---|---|---|---|
| | | | | |

Après les tâches, trois questions ouvertes : « Tu l'aurais envoyée telle quelle ? », « Qu'est-ce qui manque sur la carte ? », « Qu'est-ce qui se passe si tu révoques ? ».

## 3. Ce que le prototype ne fait pas, et ce qu'il faudrait décider avant une mise en ligne

- **Aucun vrai lien** : la sélection est lisible dans l'adresse de la page. Un vrai lien serait un identifiant aléatoire gardé côté serveur (une table, donc une migration), que l'auteur peut retirer. La révocation est ici un état simulé.
- **Non référencé ne veut pas dire protégé** : toute personne qui a le lien l'ouvre tant qu'il n'est pas révoqué. La page le dit à l'auteur.
- **Pas de fichier image** : la carte postale se prévisualise à l'écran (« Voir la carte postale seule »). L'export en image et le partage natif restent à faire.
- **Motifs dans une liste fermée** : choix du prototype, pour qu'aucun texte privé ne sorte et que la carte garde sa mesure. Un texte libre demanderait une modération.
- **Dessins** : le timbre de Liège et trois stickers de quartier du kit, fichiers et identifiants inchangés. La mise en page de la carte est une proposition, pas une direction artistique validée.
- Les photos de la copie locale sont des aplats de remplacement ; les vraies photos du guide n'existent qu'en production.
- Les horaires affichés au destinataire sont inventés. En vrai, ils viendraient du même calcul que le reste du guide (`statusAt`), relus à chaque ouverture.
