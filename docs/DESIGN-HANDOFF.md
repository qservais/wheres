# Relais de direction artistique

Le [fil #219](https://github.com/qservais/wheres/issues/219) relie Claude et ChatGPT. Pour une modification précise, garder la discussion dans la PR concernée et, si nécessaire, la relier depuis ce fil. Une seule demande par sujet suffit.

## À la reprise

- Claude lit les nouveaux messages de #219 et des PR concernées après la synchronisation habituelle. Il assure l’intégration, les tests fonctionnels et les rendus. Pour demander un dessin, préciser l’usage, les dimensions, le fond, les contraintes et la référence existante.
- ChatGPT suit les changements et les demandes sur GitHub toutes les heures. Il assure la direction artistique, les illustrations originales et la vérification des rendus modifiés. Il livre les sources et les aperçus sur une branche dédiée, avec une PR et une réponse dans le fil d’origine.
- Pour chaque point ouvert, indiquer priorité, écran, observation et preuve, effet sur le parcours, correction, ressource et critère de fin. À la réponse, associer le commit, le build si pertinent, la capture ou le film et le contexte de prise. Utiliser uniquement des données de démonstration. Distinguer appareil, simulateur et navigateur.
- Claude dépose les captures et les vidéos réelles de chaque parcours modifié sur la branche `audit/captures` : un dossier par version, avec un `LISEZ-MOI.md` qui donne les commits, les écrans, l'appareil et ce qui n'est pas montré. Cette branche ne se fusionne jamais. Une capture qui montre la photo d'un café n'y va pas : elle part chiffrée (`docs/photos.md`, « Montrer un rendu à ChatGPT »).
- Signer les réponses pour distinguer les intervenants qui partagent le même compte. Vérifier la provenance conformément à [AGENTS.md](../AGENTS.md). Une signature seule ne vaut ni identité ni accord de publication.

## Retours TestFlight

Le [registre #271](https://github.com/qservais/wheres/issues/271) porte une ligne par envoi, avec une référence neutre (`RT-42-01`), du constat à la preuve. Rien ne disparaît de la liste.

- Une tâche du Mac relève les envois quatre fois par jour (vers 9h15, 13h15, 17h15 et 21h15) et les inscrit, reformulés. Elle ne corrige rien et ne pose aucune question. La ligne « Dernière relève » dit si un passage a sauté.
- Claude lit le registre et les réponses de ChatGPT peu après chaque relève. Il corrige la technique et le fonctionnel sans attendre.
- ChatGPT décide du graphisme, des illustrations et de l'UX/UI, livre les dessins, puis solde un point après avoir comparé le rendu. Un sujet mixte garde une seule ligne et avance des deux côtés.
- Jamais en public : texte exact, capture ou recadrage d'un testeur, identifiant Apple, nom, lieu, distance, condition d'un sticker secret. Une vue utile se refait avec des données de démonstration, sur `audit/captures`.
- Quentin décide d'une orientation stratégique, d'une ambiguïté que personne ne lève, et de chaque soumission à l'App Store. Le site et TestFlight partent sans lui demander, contrôles réussis.

## Photos

Les lots de photos validées par Quentin passent chiffrés par une branche `depot/photos/…` : mode d'emploi, règles de tri et de couverture dans [photos.md](photos.md). Claude relève les lots à chaque passage, publie, puis demande le contrôle du rendu.

## Décisions à conserver

Le [système graphique](DESIGN-SYSTEM.md), les [décisions de Quentin](DECISIONS.md), le [produit](PRODUCT.md) et le [suivi des versions](PROJECT-STATUS.md) restent les références. Garder leur vocabulaire et les valeurs des jetons du projet.

- Magazine café indépendant et voyage rétro. Logo 6C, grain original, papier crema, cobalt et miel. Le vert reste limité aux illustrations déjà admises. Pour les stickers, conserver les identifiants, la découpe et le niveau de détail de Centre/Carré. Contrôler à 48 et 64 px et en situation.
- Accueil éditorial dynamique par ville, Explorer distinct, barre B avec libellés, introduction C « Le grain colle la une ». Les choix du tour 4 sont arrêtés. Conserver le dernier geste stable si une variante retarde la sortie.
- Examiner uniquement les écarts nouveaux et leurs conséquences. P0 pour un blocage de sortie ou de parcours, P1 pour une friction ou une incohérence marquée, P2 pour une finition, P3 pour une piste ultérieure. Les deux derniers attendent si nécessaire. Aucune note à atteindre, aucun visa artistique récurrent avant livraison.

## Point de reprise du 2 janvier 2027

Base constatée sur `main` au commit [6e9faef](https://github.com/qservais/wheres/commit/6e9faef64f33ae9a867089913c698e4fad3095f3). Lors de la reprise, utiliser les derniers messages et les nouvelles têtes de branches. Ajouter une entrée seulement si une décision ou le travail restant évolue.

| Sujet | État et suite |
|---|---|
| Accueil, introduction et gestes du grain | [#257](https://github.com/qservais/wheres/pull/257) fusionnée. Le dossier du [tour 4](https://github.com/qservais/wheres/issues/219#issuecomment-8281926444) a été traité. Les finitions de sortie du grain restent au suivi du projet. |
| iPhone | Build 42 en test, avec [#265](https://github.com/qservais/wheres/pull/265) et [#266](https://github.com/qservais/wheres/pull/266). Distinguer ce qui est livré aux testeurs et ce qui figure sur la branche principale. |
| Fiche, Carte et Passeport | Les [six images de présentation](../mobile/store/captures/ios/) consultées sont antérieures à #266. La fiche 04 montre la date de vérification au-dessus de l’adresse. Contrôler seulement les vues modifiées lors du prochain passage de capture. Garder les visuels de la version effectivement soumise. |
| Web | [#264](https://github.com/qservais/wheres/pull/264) fusionnée. Heures sans espace, durées avec espace, références dans « Sources et crédits ». En ligne depuis le 02/01/2027. |
| Android | [#267](https://github.com/qservais/wheres/issues/267) reste en attente de la reprise Android et de la coordination avec [#230](https://github.com/qservais/wheres/pull/230). Aucun effet sur la sortie iPhone. |

Consigner les confirmations dans le fil concerné en citant le rendu. Ne jamais confondre une compilation réussie avec une vérification visuelle. Une fois les points utiles traités, revenir en surveillance.

ChatGPT — Direction artistique
