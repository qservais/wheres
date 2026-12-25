# Étude : un coupon Apple Wallet par bon (pilote Yosh Club)

Issue #124, 25/12/2026. Étude seulement : aucun code, aucun certificat, aucune dépense, aucun build. Les faits Apple ont été relus ce jour dans la documentation officielle (liens en bas). Ce qui n'a pas pu être confirmé est marqué **non vérifié** et repris dans la partie 10.

## 1. Recommandation

**V1 : un pass « pointeur », statique, distribué par Safari.** Le pass montre le café, l'avantage, l'adresse et l'échéance, et ramène vers le bon dans Where's Coffee. Il ne contient ni code, ni QR, ni nom de membre, et n'active rien. Le bon reste dans Where's Coffee, la base reste la référence.

Pourquoi ce périmètre :

- un fichier `.pkpass` se copie et se transfère : rien de ce qu'il contient ne peut valoir preuve ;
- il tient entièrement dans le site (une route qui signe et renvoie le fichier), sans nouvelle version de l'app ;
- il ne demande ni table ni migration ;
- la mise à jour à distance dépend d'un point technique non prouvé sur notre hébergement (partie 6).

**Limites assumées de la V1**

- Un bon utilisé reste affiché comme valable dans Wallet jusqu'à son échéance. Le pass le dit : « L'état à jour est dans Where's Coffee ».
- Un bon sans échéance ne disparaît jamais de Wallet tout seul. La V1 n'a de sens qu'avec une échéance par bon, donc après #122.
- Dans l'app iOS, pas de bouton Wallet tant qu'il n'y a pas de version native (partie 3).
- Hors connexion, le pass se consulte mais le code du bon, lui, reste dans Where's Coffee.

**Ensuite, dans cet ordre** : V1.1 actualisation à distance, après un essai technique isolé ; V1.2 ajout direct depuis l'app, avec la prochaine version envoyée aux stores pour une autre raison.

## 2. Maquette, données fictives

Gabarit `coupon`. Images admises : `icon`, `logo`, `strip`. Pas de vignette ni de fond photo sur ce gabarit.

```
┌──────────────────────────────────────────────┐
│ [logo Where's Coffee?]            VALABLE    │  en-tête
│                               jusqu'au 24/01 │
├──────────────────────────────────────────────┤
│                                  ╭────────╮  │  strip 375 × 144 pt, aplat Crema
│  −5%                             │sticker │  │  champ principal posé sur le strip, à gauche
│  sur ta commande                 │ Yosh   │  │  sticker signature du café, à droite
│                                  ╰────────╯  │
├──────────────────────────────────────────────┤
│ CAFÉ                       ADRESSE           │  champs secondaires
│ The Coffee Liège           Rue de l'Exemple  │
│ · Yosh Club                1, 4000 Liège     │
│                                              │
│ ÉTAT                                         │  champ auxiliaire
│ À présenter dans Where's Coffee              │
└──────────────────────────────────────────────┘
          (aucun code-barres, aucun QR)

Dos du pass
  Ouvrir mon bon     https://wheres.coffee/fr/passport/portefeuille/#bon-EXEMPLE
  Comment ça marche  Ce pass n'est pas le bon. Au comptoir, ouvre ton bon dans
                     Where's Coffee. L'état à jour est dans Where's Coffee.
  Conditions         Usage unique. Valable jusqu'au 24 janvier 2027.
```

L'adresse et les coordonnées sont fictives ; le vrai pass reprend celles de la fiche du café.

Ressources existantes, rien de nouveau à dessiner : `public/brand/logos/logo-horizontal.svg` (logo, 160 × 50 pt au plus), `public/brand/logos/app-icon.svg` (icône, 29 × 29 pt), `public/brand/stickers/partenaires/sticker-yoshclub.svg` posé sur un aplat (strip). Chaque image en @2x et @3x. Couleurs : fond Crema `#F5EDDA`, texte et libellés Cobalt `#2044B8`. Le rendu exact (aplat, cadrage du sticker) est une décision de direction artistique.

```json
{
  "formatVersion": 1,
  "passTypeIdentifier": "pass.coffee.wheres.bon",
  "teamIdentifier": "XXXXXXXXXX",
  "serialNumber": "EXEMPLE",
  "organizationName": "Where's Coffee?",
  "description": "Bon −5% chez The Coffee Liège · Yosh Club",
  "backgroundColor": "rgb(245,237,218)",
  "foregroundColor": "rgb(32,68,184)",
  "labelColor": "rgb(32,68,184)",
  "sharingProhibited": true,
  "expirationDate": "2027-01-24T23:59:59+01:00",
  "locations": [{ "latitude": 50.0, "longitude": 5.0, "relevantText": "Ton bon −5% est valable ici" }],
  "coupon": {
    "headerFields": [{ "key": "fin", "label": "VALABLE", "value": "jusqu'au 24/01" }],
    "primaryFields": [{ "key": "offre", "label": "sur ta commande", "value": "−5%" }],
    "secondaryFields": [
      { "key": "cafe", "label": "CAFÉ", "value": "The Coffee Liège · Yosh Club" },
      { "key": "adresse", "label": "ADRESSE", "value": "Rue de l'Exemple 1, 4000 Liège" }
    ],
    "auxiliaryFields": [{ "key": "etat", "label": "ÉTAT", "value": "À présenter dans Where's Coffee" }],
    "backFields": [
      { "key": "ouvrir", "label": "Ouvrir mon bon", "value": "https://wheres.coffee/fr/passport/portefeuille/#bon-EXEMPLE" },
      { "key": "aide", "label": "Comment ça marche", "value": "Ce pass n'est pas le bon. Au comptoir, ouvre ton bon dans Where's Coffee. L'état à jour est dans Where's Coffee." },
      { "key": "conditions", "label": "Conditions", "value": "Usage unique. Valable jusqu'au 24 janvier 2027." }
    ]
  }
}
```

Limites du gabarit : 3 champs d'en-tête, 1 champ principal, 4 champs secondaires et auxiliaires au total, dos libre. Le code-barres est facultatif. `sharingProhibited` retire le bouton Partager, sans empêcher la copie du fichier.

## 3. Distribution : Safari ou app

| | Web, Safari iPhone | App iOS (coque Capacitor) |
|---|---|---|
| Fonctionnement | la route répond avec le type `application/vnd.apple.pkpass`, Safari affiche la feuille « Ajouter » | une WebView n'ouvre pas un pass toute seule : il faut du code natif qui intercepte le fichier et présente la feuille d'ajout (`PKAddPassesViewController`) |
| Nouvelle version de l'app | non | oui, donc un build et une soumission |
| Session | celle du membre dans Safari | celle de l'app, absente de Safari |
| Repli | aucun besoin | ouvrir Safari sur un lien à usage unique et de courte durée, ou ne pas proposer le bouton dans l'app |

- Bouton affiché seulement sur iPhone. Ailleurs (Android, ordinateur), rien : Google Wallet est hors de cette étude.
- Autres navigateurs iOS (Chrome, Firefox) : comportement **non vérifié**.
- Le repli « ouvrir Safari depuis l'app » demande un lien que la coque laisse sortir. Aujourd'hui tout `wheres.coffee` reste dans la WebView (`mobile/capacitor.config.ts`). Faisabilité sans nouvelle version : **non vérifiée**, à essayer sur un iPhone.
- Recommandation V1 : bouton sur le web seulement ; dans l'app, « Mes bons » reste le chemin, sans bouton Wallet.

## 4. Retour vers le bon

- Le dos du pass porte un lien vers `/fr/passport/portefeuille/#bon-<id>`. Les liens du dos sont détectés et cliquables (pas sur Apple Watch).
- La page exige déjà une session et n'affiche que les bons du membre connecté : c'est le contrôle du propriétaire. Un autre compte arrive sur son propre portefeuille, sans ce bon.
- App installée : les liens universels existent déjà (`src/lib/app-links.ts`, domaine associé dans l'app). Que ce chemin précis ouvre l'app est **à vérifier sur iPhone**. App absente : Safari, connexion, puis le bon. C'est le repli web.
- Ouvrir le pass ou suivre le lien n'active rien. L'activation de cinq minutes (#123) reste un geste dans Where's Coffee.
- L'identifiant du bon dans le lien est opaque et ne donne aucun droit.

## 5. Les deux modes partenaire

| | Code unique | Code commun (`counter_code`) |
|---|---|---|
| Dans le pass | aucun code | aucun code |
| Présentation | dans Where's Coffee | dans Where's Coffee uniquement |
| « Utilisé » connu de la base | oui (`used_at`) | non, `used_at` reste vide |
| État dans Wallet | actualisable en V1.1 | seule l'échéance le fait évoluer |

Le pass est le même dans les deux modes. Un code commun dans un pass copiable reviendrait à le publier.

## 6. Actualisation après usage ou expiration

**V1, sans actualisation.** `expirationDate` porte l'échéance ; Wallet range les pass expirés (réglage « Masquer les pass expirés », actif par défaut). Que l'expiration s'applique sans réseau est probable mais **non vérifié**.

**V1.1, avec actualisation.** Le pass déclare `webServiceURL` et un jeton propre au pass. Cinq routes à écrire : inscription d'un appareil, liste des pass modifiés, envoi du pass à jour, désinscription, journal. À chaque changement d'état, une notification vide part vers Apple et l'iPhone vient chercher le nouveau pass (`voided` pour un bon utilisé).

- Il faut deux tables (appareils inscrits, jetons), donc une migration.
- Apple documente l'envoi de la notification avec le certificat du pass (TLS client). Depuis Cloudflare Workers, la liaison `mtls_certificates` existe, mais un signalement isolé sur le forum Cloudflare (novembre 2026, sans réponse, **non confirmé**) décrit ce cas en échec. L'envoi par clé `.p8` n'est pas documenté par Apple pour les pass. **C'est le risque principal** : un essai isolé doit le lever avant tout développement. Repli : un petit relais d'envoi hors Workers, donc un service de plus.
- `wrangler dev` ne parle pas HTTP/2 : l'envoi ne se teste qu'une fois déployé.
- Si la mise à jour tarde (pas de réseau, économie d'énergie, notification perdue), le pass reste à l'ancien état. C'est sans conséquence : il ne prouve rien, le comptoir regarde Where's Coffee.
- Hors connexion : le pass s'affiche, sans changement d'état possible.

## 7. Suggestion de proximité

- `locations` : 10 lieux au plus, avec un texte. Un bon vaut pour une adresse, donc un lieu.
- Sur un coupon, seule la position compte (pas de date). Rayon court, valeur non publiée et susceptible de changer.
- Apple parle d'un affichage « passif » : aucune garantie. Il dépend aussi des réglages de localisation de Wallet chez le membre. **On ne promet rien** dans les textes.
- Aucune permission de l'app n'est touchée : c'est Wallet qui décide.

## 8. Prérequis et coûts

| Poste | Web | Natif | Compte Apple Developer |
|---|---|---|---|
| Identifiant de pass et certificat | requis | requis | oui, à créer par Quentin |
| Certificat intermédiaire Apple (WWDR G4) | requis | | non, public |
| Signature : manifeste SHA-1, PKCS #7 détaché | dans le Worker | | certificat et clé en secrets |
| Bibliothèque `passkit-generator` | un exemple Cloudflare Worker existe ; poids à mesurer | | non |
| Route de téléchargement | session, contrôle du propriétaire, `private, no-store`, limite de débit | | non |
| Feuille d'ajout dans l'app | | plugin natif, build, soumission | oui |
| Actualisation (V1.1) | 5 routes, 2 tables, envoi vers Apple | | certificat |

- **Ampleur** : V1 web, un petit chantier en une PR (une route, une dépendance, trois images, tests), sans migration. V1.1, un essai technique puis une PR avec migration et cinq routes. V1.2, un plugin natif, un build et une soumission.
- **Dépense** : aucune en plus de l'adhésion existante (99 USD par an, montant en euros non vérifié). Aucun tarif propre aux identifiants de pass n'est mentionné.
- **Renouvellement** : le certificat du pass expire (durée d'un an **non vérifiée**). Passé l'échéance, les pass installés restent visibles mais on ne peut plus en signer ni en actualiser. À inscrire au calendrier.
- **Secrets** : certificat et clé privée dans les secrets du Worker, jamais dans le dépôt.
- **Hébergement** : génération et signature compatibles Workers (`nodejs_compat` déjà actif). Seul l'envoi vers Apple est incertain.
- **Sans le compte Apple** : gabarit, images, `pass.json`, génération du manifeste et ses tests, route et contrôles d'accès. **Avec le compte seulement** : signature, donc tout ajout réel sur un iPhone.
- **Test iPhone** : indispensable pour l'ajout réel, l'écran verrouillé et la proximité.

## 9. Plan de tests

| Cas | Attendu |
|---|---|
| Ajout depuis Safari, connecté | feuille « Ajouter », pass conforme à la maquette |
| Ajout sans session | connexion demandée, jamais de fichier |
| Bon d'un autre compte | refus, sans dire si le bon existe |
| Bon utilisé ou expiré | pas de bouton, route refusée |
| Réajout du même bon | un seul pass dans Wallet (même numéro de série), à constater sur iPhone |
| Pass copié vers un autre iPhone | il s'affiche, le lien mène au portefeuille de l'autre compte, sans ce bon |
| Mauvais compte dans l'app | même résultat, aucun droit |
| Expiration | pass rangé par Wallet, avec et sans réseau |
| État obsolète (bon utilisé, pass intact) | le texte renvoie à Where's Coffee ; en V1.1, mise à jour constatée et délai mesuré |
| Accès sans app | Safari, connexion, bon affiché |
| Lien depuis le pass, app installée | l'app s'ouvre sur le bon |
| Proximité | observation seulement, aucun critère de réussite |
| Automatiques | contenu du `pass.json` sans code ni donnée de membre, manifeste, type de réponse, accès |

## 10. Non vérifié

- Durée de validité du certificat de pass.
- Expiration appliquée sans réseau ; `voided` sans mise à jour reçue.
- Envoi des notifications de pass par clé `.p8`, et par certificat depuis Workers.
- Comportement de Chrome et Firefox sur iPhone.
- Sortie vers Safari depuis l'app sans nouvelle version.
- Lien universel du portefeuille ouvrant bien l'app.
- Réajout d'un pass déjà présent dans Wallet.
- Longueur minimale du jeton du pass.
- Prix en euros de l'adhésion.

## 11. Décisions pour Quentin

1. Lancer la V1 « pointeur » sur le web, après #122 (échéance par bon) ?
2. Créer l'identifiant et le certificat de pass sur le compte Apple, et les poser en secrets ?
3. Valider le rendu du pass (aplat, sticker, textes) ?
4. Garder ou retirer la suggestion de proximité ?
5. Autoriser l'essai technique d'actualisation avant de décider de la V1.1 ?

## Sources

- https://developer.apple.com/wallet/get-started/
- https://developer.apple.com/documentation/walletpasses/pass
- https://developer.apple.com/documentation/walletpasses/creating-a-coupon-pass
- https://developer.apple.com/documentation/walletpasses/building-a-pass
- https://developer.apple.com/documentation/walletpasses/adding-a-web-service-to-update-passes
- https://developer.apple.com/documentation/walletpasses/showing-a-pass-on-the-lock-screen
- https://developer.apple.com/documentation/walletpasses/passfieldcontent
- https://developer.apple.com/library/archive/documentation/UserExperience/Conceptual/PassKit_PG/Creating.html
- https://developer.apple.com/library/archive/documentation/UserExperience/Conceptual/PassKit_PG/DistributingPasses.html
- https://developer.apple.com/support/expiration/
- https://support.apple.com/en-us/102544
- https://developers.cloudflare.com/workers/runtime-apis/bindings/mtls/
- https://github.com/cloudflare/workerd/issues/4841
- https://community.cloudflare.com/t/cloudflare-workers-outbound-mtls-to-apple-apns-consistently-returns-http-500/980002
- https://github.com/alexandercerutti/passkit-generator
