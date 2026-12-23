# Revue Apple : notes, compte de démonstration, classification

## Notes pour l'équipe de revue

À coller dans App Store Connect, section de vérification de l'app (App Review Information), champ Notes (4000 caractères maximum). Remplace d'abord `DEMO_EMAIL` et `DEMO_CODE` : voir « Compte de démonstration » plus bas.

```text
Where's Coffee? is an independent guide to specialty coffee shops, city by city (first city: Liège, Belgium), with a "coffee passport": users log their visits, collect stamps and stickers, and can join a leaderboard. The interface is in French.

HOW IT IS BUILT
A Capacitor shell that loads our own site, https://wheres.coffee. All content is ours. The web view stays within wheres.coffee; external links (directions, a café's website) open outside the app.

SIGN-IN
Browsing the guide and the map needs no account. An account is only needed for the passport.
Sign-in is passwordless: Sign in with Apple, Google, or a 6-digit code sent by email (valid 10 minutes).
Demo account: DEMO_EMAIL, code DEMO_CODE. Open the "Moi" tab, tap "Se connecter", enter the address, then the code. This account already has visits, stickers and woffees.
Any other address creates a new account.

ACCOUNT DELETION
"Moi" tab > gear icon "Paramètres" > "Données & compte" > "Supprimer mon compte" > tick the box > "Supprimer définitivement". The account and its data are deleted immediately. If the last sign-in is over 24 hours old, a new code is asked.

NATIVE FEATURES
- Haptics on stamps, stickers, likes and tabs; stickers tilt with the phone.
- Home screen quick actions: Scanner, Passeport, Carte.
- Optional weekly local notification (weekend reminder), off by default, switched on in Moi > Paramètres. No push.
- "Arrête-toi pour un café" (same screen, off by default): local notification within 200 m of a listed café the member has not visited yet; the same café never notifies twice in a week. iOS monitors the regions (UNLocationNotificationTrigger, "While Using"); no background location mode.
- Widget (home and lock screen): nearest café open right now, computed on the device; a tap opens it.
- "Mes stickers" widget and iMessage stickers: only the stickers the member earned.
- Offline screen with retry, share sheet, universal links.

PERMISSIONS
- Camera: to scan the QR code at a café's counter (decoded on the device) and to attach an optional photo to a visit (or pick one from the library).
- Location (when in use): asked once at first launch, for the cafés around you and the widget. The app works without it. "Autour de moi", "Me recentrer", "Arrête-toi pour un café" and the widget work on the device. "Je suis sur place" and visit confirmation send the position once to our server, which compares it with the cafés (150 m) and discards it. Only "confirmed" or "declared" is stored.
- Notifications: only the two optional ones above.
To test without being in Liège: open any café page and tap "J'y suis allé". The visit is saved as "notée" (unconfirmed) and appears in the passport.

WOFFEES (POINTS) AND THE "BOUTIQUE" SCREEN
Woffees are loyalty points with no monetary value. They cannot be bought, sold, transferred or cashed out: there is no payment of any kind. They are earned only through activity (visits, badges, first reviews). In "Boutique" they are exchanged for cosmetic passport stickers, or for partner café offers redeemed in person at the counter with a one-time code. Nothing is sold, so there is no in-app purchase.

USER-GENERATED CONTENT
Members can post short text reviews (280 characters, no photos), only after a visit confirmed on site. Every review has a "Signaler" (report) button; a review reported by a signed-in member is hidden immediately until we examine it, within 24 hours. Every review also has "Bloquer ce membre" (block): the member's reviews disappear for the user at once and we are notified. Abusive accounts are removed; our terms state zero tolerance for objectionable content. Contact: contact@wheres.coffee.

FRIENDS
Optional and mutual: a request goes to an exact username or from a public profile, and must be accepted. No member search, no messaging. Friends see the cafés where the other has a confirmed stamp (week only, never day, time or live position) and a monthly ranking. It can be hidden in settings.

No ads, analytics or tracking. No non-exempt encryption.
```

Coordonnées de contact demandées par le même écran : ton nom, ton téléphone, `contact@wheres.coffee`.

## Compte de démonstration

Apple teste avec un compte fourni. Ici la connexion passe par un code envoyé par e-mail, et le relecteur ne lit pas ta boîte. `src/auth/auth.ts` prévoit donc un compte de démonstration : une adresse qui reçoit toujours le même code, sans e-mail.

**A. Avec le compte de démonstration (recommandé).**

1. Choisis une adresse de démonstration dédiée sur ton domaine (jamais ton compte ni un compte avec un rôle) et un code à 6 chiffres.
2. Range-les dans deux secrets du Worker, `DEMO_EMAIL` et `DEMO_CODE` (`wrangler secret put … --env production`), jamais dans le dépôt.
3. Connecte-toi avec ce compte dans l'app ou sur le site, choisis un pseudo, puis consigne quelques visites depuis des fiches (« J'y suis allé ») pour que le passeport, la planche de stickers et le solde de woffees ne soient pas vides.
4. Reporte l'adresse et le code dans les notes ci-dessus, et dans les champs « Nom d'utilisateur » et « Mot de passe » d'App Store Connect (mets le code dans le champ mot de passe).
5. Après validation, change le code ou retire les deux secrets. Garde le compte pour les mises à jour suivantes.

**B. Sans compte de démonstration.** Supprime la ligne « Demo account » des notes et laisse « You can also use any address of your own ». Le relecteur crée son compte avec son adresse. Apple refuse parfois ce cas (règle 2.1, compte de démonstration manquant) : prévois alors de passer à A.

Google Play pose la même question (« Accès aux applications ») : mêmes identifiants, mêmes instructions.

## Suppression de compte (règle 5.1.1(v))

Onglet Moi, roue Paramètres, section Données & compte, « Supprimer mon compte », case à cocher, « Supprimer définitivement ». Fichiers : `src/pages/[lang]/profil/parametres.astro`, `src/pages/api/account/delete.ts`, `src/domain/account.ts`.

## Woffees et achats intégrés (règle 3.1.1)

Vérifié dans le code : aucun paiement en argent réel n'existe dans le produit.
- `src/domain/woffees.ts` : les seuls crédits viennent d'une visite, d'un badge, d'un premier avis ou d'une couronne (`WOFFEE_RULES`).
- `src/domain/shop.ts` : la boutique ne fait que débiter des woffees, contre une offre d'un café (`redeem`) ou un sticker (`buySticker`).
- Aucune dépendance ni route de paiement (`package.json`, `src/pages/api/`).
- `src/pages/[lang]/conditions.astro` : « gratuit, sans abonnement ni achat », woffees « sans valeur monétaire, non remboursables ni cessibles ».

Les offres des cafés sont des biens consommés sur place : elles ne relèvent pas de l'achat intégré. Si un jour des woffees se vendent, ce sera un achat intégré obligatoire sur iOS.

## Classification d'âge

**Apple : 4+**, rempli par l'API le 23/12/2026 et confirmé par Apple. Réponses au questionnaire : « Aucun » partout (violence, contenu sexuel, grossièretés, alcool, tabac et drogues, jeux d'argent, horreur, thèmes médicaux). Accès web sans restriction : Non, la webview ne sort pas de `wheres.coffee` (`mobile/capacitor.config.ts`). Jeux d'argent : Non. Concours : peu fréquents (le classement entre membres). Contenu généré par les utilisateurs : Oui (avis en texte, signalables, masqués dès le premier signalement). Messagerie : Non. Publicité : Non. Réseau social et partage de position : Non (pas de fil, un ami ne voit que la semaine d'un tampon).

**Google Play (IARC) : PEGI 3 attendu.** Catégorie du questionnaire la plus proche : « Référence, actualités ou éducatif ». Les utilisateurs peuvent interagir ou échanger du contenu : Oui (avis publics, pseudos). Partage de la position avec d'autres utilisateurs : Non. Achats numériques : Non. Public cible à déclarer : 13 ans et plus. Ne coche aucune tranche sous 13 ans, sinon les règles « Familles » s'appliquent.

Pas destiné aux enfants : ne coche ni « Made for Kids » ni le programme Familles.

## Catégories

- App Store : principale **Cuisine et boissons** (Food & Drink), secondaire **Voyages** (Travel).
- Google Play : **Cuisine et boissons**. Une seule catégorie possible.

Le guide sert à choisir où boire un café, d'où la première. Il est construit ville par ville avec une carte, d'où la seconde.

## Pays de diffusion proposés

Belgique, France, Luxembourg, Pays-Bas, Allemagne.

Le contenu se limite à Liège et l'interface est en français (`src/lib/i18n.ts` : seul `fr` est publié). La Belgique, la France et le Luxembourg lisent le français. Maastricht et Aix-la-Chapelle sont les villes voisines de Liège : les Pays-Bas et l'Allemagne verront la fiche anglaise. Ouvrir le monde entier ne coûte rien, mais quelqu'un qui installe l'app à Montréal trouvera un guide vide pour lui. Tu élargiras quand d'autres villes seront publiées.

## Risques de refus repérés

1. **4.2, « site web emballé ».** Le risque principal, déjà noté dans le design. Les notes ci-dessus listent les fonctions natives. Les raccourcis d'icône (`Info.plist`, `AndroidManifest.xml`) et l'interrupteur du rappel (`src/pages/[lang]/profil/parametres.astro`) sont dans le code. La page hors ligne est `mobile/www/offline.html`.
2. **2.1, compte de démonstration.** Voir plus haut : le code est prêt, il reste à poser les deux secrets et à remplir le compte.
3. **5.1.1, libellé de la position.** Corrigé : `Info.plist` cite les cafés autour de toi et la confirmation de visite.
4. **5.2, photos des cafés.** Les photos viennent des sites et réseaux sociaux des cafés, sans autorisation écrite (`src/pages/[lang]/mentions-legales.astro`). Apple peut demander une preuve de droits sur le contenu tiers. La procédure de retrait par e-mail aide, elle ne vaut pas autorisation.
5. **1.2, contenu généré par les utilisateurs.** Couvert : signalement et masquage, blocage d'un membre (`src/domain/reviews.ts`, `src/components/Reviews.astro`), exclusion d'un compte (`scripts/ops/exclude-member.ts`), contact. À tenir : examiner les signalements sous 24 heures.
6. **2.3, fiche et app dans des langues différentes.** La fiche anglaise annonce une app en français. C'est dit dans la description et dans les notes. Si Apple tique, retire la localisation anglaise.
7. **4.8, connexion tierce.** Couvert : « Continuer avec Apple » accompagne Google sur iPhone (`SignInPlugin.swift`, `src/pages/[lang]/connexion.astro`). Ne jamais retirer l'un sans l'autre. Reste ouvert : Apple demande de révoquer son jeton quand un compte créé avec Apple est supprimé (règle 5.1.1), ce qui exige une clé « Sign in with Apple » en secret du Worker. Pas fait.
8. **5.1.1, politique de confidentialité.** Corrigé : elle a une section « Application mobile ». Voir `confidentialite.md`, point 4.
9. **Statut de commerçant (DSA, Union européenne).** Les deux stores demandent si tu es commerçant. Le site se dit « personnel et non commercial » (mentions légales), mais la boutique relaie des offres de cafés. À toi de trancher : en commerçant, ton adresse et ton téléphone s'affichent sur la fiche.
10. **1.2, conditions d'utilisation.** Corrigé : `src/pages/[lang]/conditions.astro` cite le code à 6 chiffres, la tolérance zéro et le délai de 24 heures.
11. **Revue sur iPad.** L'app est réservée à l'iPhone (`TARGETED_DEVICE_FAMILY = 1`), mais Apple la teste souvent sur un iPad, en mode iPhone agrandi. À essayer une fois sur TestFlight : connexion, scanner, carte.
12. **Captures.** Corrigé : `captures/` a l'écran Passeport, placé en deuxième sur la fiche.
