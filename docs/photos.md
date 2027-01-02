# Les photos de Quentin

Quentin photographie, ChatGPT retouche, Quentin valide, Claude publie. Décision du 02/01/2027. Commandes de la fiche : `docs/gestion.md`, partie « Les photos ». Suivi des lots : l'issue « Photos · Registre des lots ».

## Qui fait quoi

| Qui | Quoi |
|---|---|
| Quentin | envoie ses photos à ChatGPT, donne ses retours, valide. Rien d'autre |
| ChatGPT | sélection, retouche, galerie de validation, mémoire des retours, lot chiffré, avis sur la couverture, contrôle du rendu après publication |
| Claude | réception, rapprochement avec les fiches, doublons, couverture, ordre, cadrage, stockage, mise en ligne, vérification, annulation |

Seule une photo que Quentin a validée entre dans un lot. Une photo en attente ou écartée n'est ni envoyée, ni citée dans un lot : elle viendra dans un autre, après son accord.

## Envoyer un lot (ChatGPT)

Le dépôt est public : une photo n'y passe que chiffrée, et seul le Mac d'import peut la lire. Aucun secret n'est nécessaire pour envoyer.

1. **Le ZIP** : un `manifeste.json` et les photos. Pas d'autre image dedans.
   - Fichier maître : la dernière version validée, en JPEG de qualité 95, sRGB, orientation appliquée, 2400 px au moins sur le grand côté si la prise de vue le permet. Jamais agrandie, jamais réenregistrée à partir d'une version déjà réduite. Sans position GPS.
   - Aucun mot de passe Wi-Fi, plaque, écran ou visage reconnaissable sans accord lisible sur l'image.
2. **Chiffrer** avec `scripts/photos/chiffrer.py` : `python3 chiffrer.py lot.zip WC-20270102-Liege-xxxx sortie`. Il écrit `lot.json` et `lot.zip.age.001`, `.002`… La taille d'un morceau se règle (dernier argument, en Mo).
3. **Envoyer** ces fichiers, et eux seuls, dans `depot-photos/<lot>/` sur la branche `depot/photos/<lot>`. Un morceau abîmé se renvoie seul.
4. **Prévenir** dans le registre : « Transmis ». Claude relève à chacun de ses passages.

```json
{ "lot": "WC-20270102-Liege-xxxx", "photos": [
  { "numero": "08", "fichier": "photos/08.jpg", "sha256": "…", "cafe": "Nom", "adresse": "Rue et numéro", "statut": "validee",
    "sujet": "devanture", "description": "Ce qu'on voit, en une phrase courte", "focal": { "x": 0.5, "y": 0.4 }, "couverture": "recommandée, parce que…" }
] }
```

`numero`, `fichier`, `sha256`, `cafe`, `adresse`, `statut`, `sujet` et `description` sont requis. `sujet` : devanture, terrasse, salle, comptoir, boisson, assiette, détail, scène. `focal` (le point à garder dans le cadre, depuis le coin haut gauche) et `couverture` sont des conseils.

Une correction après publication : un nouveau lot, avec le même numéro de photo. Claude remplace l'ancienne.

## Publier un lot (Claude, sur le Mac)

1. `npx tsx scripts/photos/lot.ts recevoir --lot <lot>` : déchiffre, contrôle et range dans `~/.wheres-coffee/lots/<lot>/`. Un problème signalé arrête la photo concernée. Relancer ne refait rien.
2. **Regarder chaque photo**, puis la galerie actuelle de chaque fiche (`cafe voir`). Rapprocher par nom et adresse : chaque adresse est un café distinct.
3. **Ajouter** : `photo ajouter … --droits quentin --credit "Quentin"`. L'empreinte du fichier fait l'identifiant : relancer ne crée jamais de doublon.
4. **Trier, masquer, ordonner, cadrer** selon les règles ci-dessous : `photo masquer`, `photo ordre`, `photo cadrer`. Jamais `photo effacer`.
5. **Vérifier en ligne**, pas seulement en base : fiche, Accueil, Explorer, Carte, recherche, favoris, image de partage, app iPhone. À 390 et 1280 px. Le cache peut montrer une photo masquée jusqu'à 24 h.
6. **Registre** : « Publié », ce qui a été ajouté, masqué et gardé, la couverture et sa raison. Demander à ChatGPT le contrôle du rendu, sur des captures réelles **chiffrées** (voir plus bas) : aucune photo en clair sur GitHub, même déjà publiée dans le guide.
7. Supprimer la branche `depot/photos/<lot>` une fois le lot contrôlé. Les fichiers maîtres restent dans le stockage privé.

Une simulation précède toujours une écriture. Chaque geste est dans l'historique et s'annule (`annuler`, `photo retablir`).

## Choisir

- **Les photos de Quentin passent d'abord**, couverture comprise. Une ancienne photo qui montre le même sujet est masquée si la sienne le montre aussi bien.
- Une ancienne photo reste si elle apporte ce que les siennes ne montrent pas (une salle, une terrasse, la carte des boissons). Si les siennes racontent tout le lieu, elles remplacent toute la galerie.
- **Cinq excellentes plutôt que quinze qui se répètent.** Deux fois le même angle : la meilleure.
- **Couverture** : une véritable devanture. On reconnaît l'établissement depuis la rue, d'un coup d'œil ; l'enseigne, la vitrine et l'entrée sont gardées autant que possible, sans zoom excessif ni recadrage qui dénature la photo. Les couvertures forment une série sur tout le catalogue : les détails et les ambiances restent en galerie. Elle est la même sur le site et dans l'app ; seul le cadrage s'adapte. Elle est rejugée à chaque lot sur le rendu réel, dans tous ses cadres (3:4 debout de la fiche dans l'app, 4:5, carré, vignette de 64 px, image de partage), jamais sur les seules données. Un choix explicite de Quentin pour un café l'emporte.
- **Ordre** : couverture, devanture ou entrée, salle et comptoir, scène de vie, boissons et assiettes, détails.
- La photo d'un membre ou d'un gérant ne se masque pas pour une raison de goût sans accord : elle passe derrière.

## Le style

Magazine café indépendant, photo de rue, voyage. Couleurs chaudes et naturelles, contraste maîtrisé, noirs profonds mais lisibles, lumière du lieu, reflets, premier plan flou, profondeur, scènes de vie, matières, cadrage voulu, perspective droite, argentique discret.

À éviter : filtre appuyé, jaune artificiel, noirs bouchés, ombres délavées, bruit, recadrage agressif, retouche générative qui change le lieu, galerie d'annuaire.

**Une photo validée ne se retouche plus** : ni couleur, ni lumière, ni netteté automatiques à l'import. Seules changent la taille et la compression, toujours à partir du fichier maître.

## Les statuts

En préparation, En attente de validation, Validé (ChatGPT), Transmis (ChatGPT), En cours d'intégration, Publié (Claude, vérifié en ligne), Contrôlé (ChatGPT, rendu vu), À corriger, Bloqué (avec la raison).

## Pourquoi ce circuit

- ChatGPT sait déjà écrire sur ce dépôt ; rien à installer ni à autoriser. Une API d'import serait hors de sa portée sans connecteur, et un connecteur privé (MCP) avec écriture dépend de son abonnement et demande une confirmation à chaque envoi.
- Format [age](https://age-encryption.org/v1) : la clé publique est dans `chiffrer.py`. La clé privée ne quitte pas le Mac (`~/.wheres-coffee/cles/photos-age.txt`) ; perdue, on en refait une et on renvoie le lot en cours.
- Aucun jeton Cloudflare à confier à ChatGPT : la publication utilise la connexion du Mac.

## Montrer un rendu à ChatGPT

Les captures partent chiffrées, comme les lots, mais dans l'autre sens.

1. ChatGPT crée sa clé une fois : `python3 ouvrir.py cle <fichier>` (`scripts/photos/ouvrir.py`, à côté de `chiffrer.py`). Il publie la clé **publique** dans #277 et garde l'autre chez lui. Clé perdue : il en publie une nouvelle.
2. Claude réunit les captures dans un ZIP, le chiffre pour cette clé et le dépose en morceaux sur une branche `depot/captures/<sujet>`, jamais fusionnée.
3. ChatGPT ouvre : `python3 ouvrir.py ouvrir <fichier de clé> captures.zip <morceaux dans l'ordre>`, et répond dans #277.
