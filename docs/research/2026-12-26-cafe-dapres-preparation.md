# « Le café d'après » : préparation du pilote éditorial

Prototype privé de l'issue 153. Page `/fr/dev/cafe-dapres/`, servie en dev seulement (404 en ligne), sur des personnes, des comptoirs et des propos inventés. **Personne n'a été contacté, aucun entretien n'a eu lieu, rien n'est publié.** Ce document prépare un essai réel ; il ne le lance pas.

## L'idée

Trois portraits autour d'une seule question : « Ton jour de congé, tu vas boire ton café chez qui ? » Chaque personne donne une autre adresse, sa boisson et une raison précise. Le portrait suivant se passe au comptoir qu'elle vient de citer : A envoie chez B, B envoie chez C, et le troisième portrait ferme la série. Ce n'est pas un classement : personne n'est « meilleur », chacun dit où il va.

## Ce que le prototype montre

- La série en un coup d'œil, puis les trois portraits, en deux formats : le bloc sur la fiche du café (mobile) et la story verticale 9:16.
- Les trois fiches de préparation, avec l'état de chaque autorisation.
- Quatre cas à relire, depuis les pastilles en haut de page : citation refusée, photo indisponible, étape retirée, aucun accord.

Règles appliquées par `src/lib/cafe-dapres.ts`, prouvées par `tests/unit/cafe-dapres.test.ts` et `tests/e2e/cafe-dapres.spec.ts` (ce sont des tests techniques, pas des lectures humaines) :

| Ce qui manque | Ce qui s'affiche |
|---|---|
| Accord de citation | Pas de guillemets. Le café, la boisson et la raison formulée par le guide restent |
| Photo ou accord photo | Pas de portrait, pas de crédit, pas d'image de remplacement |
| Accord de diffusion (étape retirée) | L'étape disparaît, la série se renumérote et dit « La série continue chez… » |
| Tous les accords de diffusion | Rien ne s'affiche, même en partie |

Aucun témoignage n'est inventé pour combler un manque.

## Trame d'entretien (dix minutes, au comptoir, hors coup de feu)

1. Ton jour de congé, tu vas boire ton café chez qui ? (une seule adresse, pas la tienne)
2. Tu y prends quoi ?
3. Pourquoi là, précisément ? (un détail qu'on peut vérifier sur place : une boisson, un geste, un moment de la journée)
4. Tu y vas plutôt quand ?
5. Si on ne gardait qu'une phrase de toi, ce serait laquelle ?

À ne pas demander : un classement, un avis sur une autre adresse, un chiffre, une comparaison de prix.

## Contrôle des autorisations, avant toute publication

Trois accords distincts par personne, chacun écrit et daté. Un accord ne vaut pas pour les deux autres.

| Accord | Qui le donne | Ce qu'il couvre |
|---|---|---|
| Diffusion du portrait | La personne, et le gérant du comptoir où elle travaille | Son prénom, son rôle, le nom du comptoir, sur la fiche et en story |
| Citation | La personne, après relecture du texte exact | La phrase entre guillemets, mot pour mot |
| Photo | La personne et l'auteur de la photo | Le portrait et son crédit |

Et pour chaque étape :

- Le comptoir cité comme « café d'après » est prévenu avant publication, même s'il n'a pas de portrait. Être cité n'est pas un partenariat, et le texte ne le laisse pas entendre.
- Un retrait reste possible après publication : l'étape disparaît, la série se referme autour. Son comptoir reste nommé par le portrait qui le recommande tant que ce n'est pas tranché : la page le signale sous « Avant un essai réel ».
- Les accords, les refus, les verbatims non relus, les coordonnées et les notes d'entretien restent hors du dépôt public. Le fichier de démonstration ne servira pas de modèle de stockage pour de vraies données.

## Ce qui attend une décision ou une autorisation avant un essai réel

- Le oui de Quentin pour contacter des cafés (aucune prise de contact n'est autorisée aujourd'hui).
- Le choix des trois comptoirs et de l'ordre de la chaîne.
- Les trois accords par personne, plus l'accord de chaque gérant.
- Le shooting des portraits (Quentin fait ses propres photos).
- L'endroit où le bloc apparaît sur la fiche, et si la story part sur les réseaux.
- Si une étape est retirée, garde-t-on la mention de son comptoir dans le portrait précédent ? Le prototype la garde ; à trancher avec le comptoir concerné.
- Si une citation est refusée, la raison formulée par le guide est-elle relue par la personne ? Le prototype l'affiche ; proposition : oui, toujours.

## Ce que le prototype ne dit pas

- Les portraits sont des espaces réservés : aucune photo, aucun visage.
- Le lien vers la fiche du comptoir suivant n'existe pas : les comptoirs sont fictifs. Dans un essai réel, « Portrait suivant » mènerait à la fiche du guide.
- Le bloc n'est branché sur aucune fiche et aucun système de publication n'a été ajouté.
- Aucune lecture par de vraies personnes n'a été observée.
