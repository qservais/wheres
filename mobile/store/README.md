# Kit stores

Tout ce qu'il faut coller dans App Store Connect et la Google Play Console pour publier Where's Coffee? (`coffee.wheres.app`).

## Contenu

- `fr/`, `en/` : textes des fiches, un fichier par champ, aux noms fastlane. iOS : `name`, `subtitle`, `promotional_text`, `description`, `keywords`, `release_notes`, `support_url`, `marketing_url`, `privacy_url`. Android : `title`, `short_description`, `full_description`. Le français est la langue principale (`fr-FR`), l'anglais sert de repli (`en-US` sur Google Play, `en-GB` ou `en-US` sur l'App Store).
- `confidentialite.md` : réponses aux questionnaires « App Privacy » et « Sécurité des données », avec le fichier du code qui justifie chacune.
- `revue-apple.md` : notes pour la revue Apple (en anglais), compte de démonstration, classification d'âge, catégories, pays, risques de refus.
- `captures.mjs` : prend les captures Android en mode app, dans `captures/android/` (1080 × 1920). Celles de l'iPhone, dans `captures/ios/` (1320 × 2868, sans transparence), viennent de l'app native au simulateur iPhone 18 Pro Max, sur le site de démonstration (`mobile/ios/tests/README.md`).
- `verifier.mjs` : contrôle les longueurs, les mots-clés et les URL.

## Publier, dans l'ordre

1. Créer les comptes : Apple Developer Program (99 $ par an) et Google Play Console (25 $ une fois). Un compte Google Play personnel récent doit d'abord faire tourner un test fermé (12 testeurs pendant 14 jours, à confirmer dans la console) avant la production.
2. Créer la fiche de l'app dans chaque console avec l'identifiant `coffee.wheres.app` et le nom « Where's Coffee? ».
3. Lancer `node mobile/store/verifier.mjs`, puis coller les textes de `fr/` et de `en/`.
4. Lancer le site (`npm run dev`), puis `node mobile/store/captures.mjs`. Avec `PASSPORT_COOKIE` (le cookie de session d'un compte de test, comme pour les tests e2e), l'écran Passeport est inclus. Téléverser les images.
5. Répondre aux questionnaires avec `confidentialite.md` et `revue-apple.md` (confidentialité, classification d'âge, catégorie, pays). Lire d'abord les points incertains de `confidentialite.md`.
6. Préparer le compte de démonstration (`revue-apple.md`), coller les notes de revue, envoyer le build (mode d'emploi dans `mobile/README.md`) et soumettre.

Une nouveauté du site arrive dans l'app sans repasser par ici. On ne revient à ce dossier que pour une nouvelle version native ou un changement de fiche.
