# Questionnaires de confidentialité : réponses à donner

Réponses pour « App Privacy » (App Store Connect) et « Sécurité des données » (Google Play), déduites du code le 22/12/2026. Chaque ligne cite le fichier qui la justifie. Les points à trancher sont regroupés à la fin : lis-les avant de valider les formulaires.

L'app charge le site dans une webview. Apple demande de déclarer ce qui est collecté par ce trafic web, donc ce document décrit le site tel qu'il tourne dans l'app.

## Ce que le code fait

| Donnée | Où elle va | Liée au compte | Preuve |
|---|---|---|---|
| Adresse e-mail | Serveur, table `user`. Sert à la connexion par code | Oui | `src/auth/auth.ts` (plugin `emailOTP`), `src/db/schema.ts` |
| Nom, nom public (facultatif), pseudo | Serveur, table `user`. Le pseudo est public si le profil ou le classement est activé | Oui | `src/pages/[lang]/profil/parametres.astro`, `src/domain/account.ts` |
| Visites (café, jour, statut confirmée ou déclarée), favoris, liste « À visiter », « j'aime » | Serveur | Oui | `src/pages/api/visits.ts`, `src/domain/collection.ts`, `src/domain/account.ts` |
| Boisson prise lors d'une visite (facultative, liste fixe) | Serveur | Oui | `src/db/schema.ts` (`VISIT_DRINK`) |
| Amis : demandes (pseudo saisi, date), amitiés, choix de cacher ses passages | Serveur. Un ami accepté voit les cafés tamponnés et la semaine, jamais le jour ni l'heure | Oui | `src/domain/friends.ts`, `src/db/schema.ts` (`friendships`) |
| Choix de recevoir le récap du mois, date du dernier envoi | Serveur | Oui | `src/db/schema.ts` (`email_recap`) |
| Note privée d'une visite | Serveur, jamais publique | Oui | `src/pages/api/visits.ts` (`notePrivate`) |
| Photo d'une visite (facultative, 8 Mo max) | Stockage R2 sous `visits/<id du membre>/`, jamais publique | Oui | `src/pages/api/visits.ts` (`storeVisitPhoto`), `src/domain/account.ts` |
| Avis (280 caractères, étiquettes), signalements d'avis | Serveur. Les avis sont publics, avec le pseudo | Oui | `src/domain/reviews.ts`, `src/pages/api/reviews/index.ts` |
| Badges, stickers, woffees, échanges de la boutique | Serveur | Oui | `src/domain/badges.ts`, `src/domain/woffees.ts`, `src/domain/shop.ts` |
| Jours où le membre a ouvert une page en étant connecté (la date seule, 31 jours) | Serveur, table `activity_days` | Oui | `src/middleware.ts`, `src/domain/account.ts` |
| Adresse IP et User-Agent de la session | Serveur, table `session` | Oui | `src/db/schema.ts` (`ip_address`, `user_agent`), `src/auth/auth.ts` (`cf-connecting-ip`) |
| Revendication d'un café par son gérant : rôle, e-mail professionnel, justificatif | Serveur et R2 (`claims/`) | Oui | `src/domain/claims.ts`, `src/domain/account.ts` |
| Position pour « Autour de moi », « Me recentrer » et le bouton « J'y suis » (si déjà permise) | Reste sur l'appareil. Le tri par distance et le centrage se font dans la page ou dans l'app. Sur iPhone, ni le cadrage ni le café tirés de la position ne sont écrits dans les réglages de l'app | Non | `src/lib/locate.ts` (première ligne), `src/pages/[lang]/explore.astro`, `src/pages/[lang]/carte.astro`, `mobile/ios/App/App/Map/CarteView.swift`, `mobile/ios/App/Shared/MapContext.swift` (`saved`) |
| Position pour « Arrête-toi pour un café » et le widget (iPhone) | Reste sur l'appareil : l'iPhone télécharge la liste publique (`GET /api/cafes.json`, sans position) et compare lui-même | Non | `mobile/ios/App/Shared/Cafes.swift`, `mobile/ios/App/App/NearbyPlugin.swift`, `mobile/ios/App/Widget/NearbyWidget.swift` |
| Position pour « Je suis sur place » (scanner) | Envoyée une fois au serveur (`POST /api/nearby`), comparée aux coordonnées des cafés, puis jetée | Non (rien n'est gardé) | `src/pages/api/nearby.ts` |
| Position pour confirmer une visite | Envoyée une fois au serveur (`lat`, `lon`, `accuracy` dans le `POST /api/visits`), comparée aux coordonnées du café (150 m), puis jetée. Seul le statut est enregistré | Non (rien n'est gardé) | `src/components/CafeActions.astro` (`getCurrentPosition`), `src/pages/api/visits.ts`, `src/domain/collection.ts` (`confirmationFor`) |
| Image de la caméra pendant le scan du QR code | Reste sur l'appareil, décodée par jsQR | Non | `src/scripts/qr-scanner.ts` |
| Réglages du rappel du week-end et de la pause café du jour | Restent sur l'appareil (`localStorage`) | Non | `src/scripts/native.ts` (`wc:app:weekend-reminder`, `wc:app:daily`) |
| Cookie `wc_like` (« j'aime » sans compte) | Identifiant aléatoire, le serveur n'en garde qu'un hachage | Non | `src/lib/voter.ts` |

Traceurs tiers : Google Analytics 4 par Tag Manager, seulement après « Accepter » (`src/scripts/analytics.ts`, `docs/mesure-audience.md`). Déclaré chez Apple le 24/12/2026. **À déclarer chez Google Play avant la première publication.** Pas de pixel, pas de SDK publicitaire. Les polices sont servies par le site (`/fonts/`, `src/layouts/Base.astro`). Les plugins Capacitor installés (`mobile/package.json` : app, haptics, share, splash-screen, status-bar, local-notifications) n'envoient rien à un tiers.

Deux hôtes tiers sont contactés :
- `tiles.openfreemap.org`, pour les tuiles et les polices de la carte. Sur iPhone, la Carte native le contacte directement, avec MapLibre Native, dès l'ouverture de l'onglet (`mobile/ios/App/App/Map/`) ; ailleurs, c'est la webview (`src/lib/map-style.ts`). Il reçoit l'adresse IP et la zone affichée, sans cookie de session ni identifiant de compte. Les tuiles déjà vues restent dans un cache sur l'appareil, zone autour de la position comprise.
- `maps.googleapis.com`, depuis la webview, seulement quand le membre touche « Voir les horaires Google » sur une fiche (`src/components/GooglePlaceBlock.astro`). Rien n'est chargé avant ce geste.

Les liens « Y aller » (Plans, Google Maps, Waze, Citymapper) ouvrent une autre appli : `mobile/capacitor.config.ts` limite la navigation de la webview à `wheres.coffee`.

Chiffrement en transit : oui. La webview ne charge que `https://wheres.coffee` (`mobile/capacitor.config.ts`), la Carte native de l'iPhone lit `https://tiles.openfreemap.org`, les cookies de session sont `Secure` (`src/auth/auth.ts`, `useSecureCookies`), et aucun trafic en clair n'est autorisé dans la configuration Capacitor.

## Apple : App Privacy

**« Collectez-vous des données depuis cette app ? »** Oui. Publié dans App Store Connect, à jour au 24/12/2026 avec la mesure d'audience.

| Type de données (libellé Apple) | Collecté | Finalité | Lié à l'utilisateur | Suivi |
|---|---|---|---|---|
| Coordonnées, Adresse e-mail | Oui | Fonctionnalité de l'app | Oui | Non |
| Coordonnées, Nom | Oui (nom public facultatif) | Fonctionnalité de l'app | Oui | Non |
| Contacts | Oui (liste d'amis : Apple y range le « graphe social » ; le carnet d'adresses du téléphone n'est jamais lu) | Fonctionnalité de l'app | Oui | Non |
| Contenu utilisateur, Photos ou vidéos | Oui (photo de visite facultative, justificatif de revendication) | Fonctionnalité de l'app | Oui | Non |
| Contenu utilisateur, Autre contenu utilisateur | Oui (visites, notes privées, avis, favoris) | Fonctionnalité de l'app | Oui | Non |
| Identifiants, Identifiant utilisateur | Oui (identifiant de compte, pseudo) | Fonctionnalité de l'app | Oui | Non |
| Données d'utilisation, Interactions avec le produit | Oui (jours d'activité, « j'aime », et mesure d'audience si le membre l'accepte) | Fonctionnalité de l'app, Analyses | Oui | Non |
| Diagnostic, Autres données de diagnostic | Oui (adresse IP et User-Agent de la session, pour la sécurité) | Fonctionnalité de l'app | Oui | Non |
| Position, Position exacte | Non | | | |
| Position, Position approximative | Oui (Google la déduit de l'adresse IP, seulement avec accord) | Analyses | Non | Non |
| Identifiants, Identifiant de l'appareil | Oui (cookie `_ga`, seulement avec accord) | Analyses | Non | Non |
| Tout le reste (santé, finances, historique de navigation, historique de recherche, achats, données publicitaires, données sensibles) | Non | | | |

**« Utilisez-vous ces données à des fins de suivi ? »** Non. Aucune donnée n'est croisée avec celles d'un tiers pour de la publicité, ni transmise à un courtier en données. Pas de demande App Tracking Transparency à prévoir.

Pourquoi la position n'est pas déclarée : pour Apple, « collecter » veut dire garder la donnée plus longtemps que le temps de répondre à la requête. La page [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/) précise qu'une donnée envoyée au serveur puis jetée aussitôt n'a pas à être déclarée. C'est le cas de la position de confirmation, et « Autour de moi » ne quitte pas l'appareil.

URL de la politique de confidentialité : `https://wheres.coffee/fr/confidentialite/` (route `src/pages/[lang]/confidentialite.astro`).

## Google Play : Sécurité des données

**Collecte ou partage de données utilisateur :** Oui.
**Données chiffrées en transit :** Oui.
**Les utilisateurs peuvent demander la suppression de leurs données :** Oui.
**Création de compte :** Oui, par « nom d'utilisateur et autre méthode d'authentification » (adresse e-mail et code à 6 chiffres). Apple et Google ne sont proposés que sur iPhone (`src/pages/[lang]/connexion.astro`, `nativeSignIns`).
**Examen de sécurité indépendant :** Non.

| Type de données (libellé Google) | Collectée | Partagée | Traitée de façon éphémère | Obligatoire ou facultative | Finalités |
|---|---|---|---|---|---|
| Position, Position exacte | Oui | Non | Oui | Facultative | Fonctionnalités de l'appli |
| Infos personnelles, Adresse e-mail | Oui | Non | Non | Facultative (on explore sans compte) | Fonctionnalités de l'appli, Gestion du compte |
| Infos personnelles, Nom | Oui | Non | Non | Facultative | Fonctionnalités de l'appli |
| Infos personnelles, ID utilisateur | Oui | Non | Non | Facultative | Fonctionnalités de l'appli, Gestion du compte |
| Photos et vidéos, Photos | Oui | Non | Non | Facultative | Fonctionnalités de l'appli |
| Fichiers et documents | Oui (justificatif d'un gérant) | Non | Non | Facultative | Prévention de la fraude, sécurité et conformité |
| Activité dans l'appli, Interactions avec l'appli | Oui (visites, favoris, jours d'activité) | Non | Non | Facultative | Fonctionnalités de l'appli |
| Activité dans l'appli, Autre contenu généré par l'utilisateur | Oui (notes privées, avis) | Non | Non | Facultative | Fonctionnalités de l'appli |
| Tout le reste (infos financières, santé, messages, audio, agenda, contacts, navigation web, infos et performances de l'appli, appareil ou autres ID) | Non | | | | |

Pourquoi la position est déclarée chez Google et pas chez Apple : Google demande d'inscrire dans le formulaire une donnée envoyée hors de l'appareil même si elle n'est traitée que le temps de la requête, en cochant « traitée de façon éphémère ». Elle n'apparaît alors pas sur la fiche ([aide Google Play](https://support.google.com/googleplay/android-developer/answer/10787469)). « Autour de moi » reste sur l'appareil et n'est pas à déclarer.

Pourquoi « Partagée : Non » partout : Cloudflare héberge le site, la base, les photos et l'envoi des e-mails en tant que prestataire (`src/lib/email.ts`, `src/pages/[lang]/mentions-legales.astro`), ce que Google ne compte pas comme un partage. Un avis publié avec le pseudo est une action voulue par le membre.

## Suppression de compte

Chemin dans l'app : onglet **Moi**, roue **Paramètres**, section **Données & compte**, **Supprimer mon compte**, cocher la case, **Supprimer définitivement**.

- Page : `src/pages/[lang]/profil/parametres.astro` (section `#donnees`).
- Action : `POST /api/account/delete` (`src/pages/api/account/delete.ts`), puis retour à l'accueil.
- Effet, immédiat (`deleteAccount` dans `src/domain/account.ts`) : compte, sessions, visites, notes, photos de visite et justificatifs dans R2, favoris, badges, woffees, échanges, stickers, avis, « j'aime » et signalements. Le journal des modifications de fiches est gardé, sans l'identifiant du membre.
- Export avant suppression : même écran, **Exporter mes données** (`GET /api/account/export`, fichier JSON).

URL web à donner à Google Play (« URL de suppression de compte ») : `https://wheres.coffee/fr/confidentialite/`. La page est publique, nomme Where's Coffee?, explique la suppression depuis le profil, ce qui est effacé, les durées de conservation, et donne `contact@wheres.coffee` pour une demande sans l'app. Voir le point 3 ci-dessous.

« Proposez-vous de supprimer des données sans supprimer le compte ? » (facultatif) : réponds Non. Le membre peut supprimer une visite, une photo ou un avis dans l'app (`src/pages/api/visits/[id]/delete.ts`, `photo.ts`), mais aucune page web publique ne décrit cette démarche, et Google demande une URL.

## Points incertains, à trancher avant de valider

1. **Adresse IP de la session.** Apple n'a pas de case « adresse IP » et demande de la ranger selon l'usage. Ici elle sert à la sécurité des sessions : « Autres données de diagnostic » est mon choix le plus proche, pas une certitude. Google n'a pas de case non plus : je ne la déclare pas.
2. **Tuiles OpenFreeMap.** Après « Me recentrer » ou « Autour de moi », la carte (page du site ou Carte native) demande à `tiles.openfreemap.org` les tuiles autour de la position. Ce tiers voit donc une adresse IP et une zone approximative. Je ne l'ai pas déclaré comme collecte de position (aucun identifiant, pas de coordonnées envoyées), mais c'est une lecture, pas un fait établi. La politique de confidentialité le cite parmi les destinataires (`src/pages/[lang]/confidentialite.astro`).
3. **URL de suppression pour Google Play.** Google veut une page qui met en avant les étapes de suppression. La politique de confidentialité les contient, dans « Vos droits », en bas de page. Si Google la refuse, il faudra une page publique dédiée (par exemple `/fr/supprimer-mon-compte/`). Elle n'existe pas aujourd'hui.
4. **Politique de confidentialité.** Réglé : elle a une section « Application mobile » (code à 6 chiffres, appareil photo, rappel du week-end, cafés à proximité). Apple compare le texte et l'app : à relire si l'app gagne une permission.
5. **Politique en français seulement.** `/en/confidentialite/` renvoie 404 (`src/lib/i18n.ts` : seul `fr` est publié). La fiche anglaise pointe donc vers la page française.
6. **Journaux de l'hébergeur.** La politique annonce des journaux techniques « conservés quelques jours » par Cloudflare. Je n'ai pas pu vérifier leur contenu ni leur durée depuis le code. Une recherche (`/fr/explore/?q=…`) passe par l'URL et pourrait y figurer. Non déclaré.
7. **Cookie `wc_like`.** Identifiant aléatoire haché, sans lien avec un compte. Non déclaré comme identifiant d'appareil. Lecture défendable, non vérifiée auprès des stores.
8. **« Facultative » chez Google.** J'ai marqué toutes les données facultatives parce que l'app s'utilise sans compte. Si tu considères le passeport comme la fonction principale, l'adresse e-mail devient « obligatoire ».
9. **Libellé de permission de la position.** Réglé : `mobile/ios/App/App/Info.plist` cite les usages : les cafés autour de toi (app et widget), la notification de proximité et la confirmation de visite (c'est là que la position part au serveur). Côté Android, `AndroidManifest.xml` déclare caméra, position et notifications, ce qui colle avec les réponses ci-dessus.
10. **Manifeste de confidentialité iOS.** `mobile/ios/App/App/PrivacyInfo.xcprivacy` déclare UserDefaults (motif CA92.1 : lu et écrit par l'app seule, pour l'intro et les cafés surveillés), sans suivi. Les extensions n'utilisent aucune API « à motif obligatoire ». Capacitor et MapLibre Native embarquent chacun le leur ; celui de MapLibre ne déclare ni suivi ni donnée collectée. À compléter si du code natif ou un plugin lit des dates de fichier, l'espace disque, le temps depuis le démarrage ou les claviers actifs.
