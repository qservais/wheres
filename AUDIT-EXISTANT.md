# Audit de l'existant, 23 décembre 2026

Point de départ : `main` au commit `e170c13` (#43). Ce document suit la feuille de route V2. Chaque constat porte son niveau de preuve :

- **Reproduit** : un test échouait avant la correction et passe après.
- **Mesuré** : un chiffre, avec ses conditions.
- **Lu** : visible dans le code, effet non reproduit.
- **Hypothèse** : à vérifier.

Les chiffres sur les membres et les règles des stickers mystère ne figurent pas ici : le dépôt est public.

## 1. Ce qui existe et n'a pas été refait

Explorer, carte, fiches, galeries, scanner, passeport, journal, planche, portefeuille, boutique, avis, classements, séries avec joker, quête de la semaine, amis, récap mensuel, bilan annuel, portail propriétaire, app Capacitor. Tous ces parcours ont leurs tests. Trois garde-fous récents sont conservés tels quels : le cadrage de la carte pendant un filtre (`tests/e2e/carte-viewport.spec.ts`), l'intro courte et les onglets préparés d'avance (`src/scripts/tab-ahead.ts`).

## 2. Problèmes trouvés et corrigés

| # | Problème | Preuve | Correction |
|---|---|---|---|
| 1 | Une position d'aujourd'hui pouvait confirmer un passage daté d'un autre jour | Reproduit | `src/pages/api/visits.ts:52` : la position ne compte que pour aujourd'hui ; le ticket l'explique |
| 2 | Un café fermé définitivement pouvait recevoir un tampon confirmé | Reproduit | `src/domain/collection.ts:74` ; un café fermé temporairement ne change pas |
| 3 | Les bornes de position différaient entre « Autour de moi » et le tampon | Reproduit | une seule règle, `isPosition`, `src/domain/collection.ts:38` |
| 4 | Stickers et woffees écrits en deux temps : une panne entre les deux laissait un sticker sans sa prime | Reproduit | une seule écriture groupée, `src/domain/badges.ts:127` et `src/domain/woffees.ts:40` |
| 5 | Deux demandes simultanées pouvaient annoncer deux fois le même sticker | Reproduit | l'annonce vient des lignes réellement écrites |
| 6 | Remplacer la photo d'une visite laissait l'ancienne dans le stockage | Reproduit | `src/pages/api/visits.ts:63`, après l'écriture de la nouvelle |
| 7 | Un code comptoir saisi dans la validation interne répondait « introuvable » | Reproduit | message clair au gérant de ce café seulement, `src/domain/shop.ts:100` |
| 8 | Rien ne limitait le nombre de tampons, d'échanges et de validations par minute | Lu | limites par membre : 20, 10 et 30 |
| 9 | Le journal envoyait toutes les visites, même hors filtre | Mesuré | tranches de 30, `src/domain/collection.ts:241` |
| 10 | Couronnes : une requête par café visité | Mesuré | une seule requête, `src/domain/leaderboard.ts:165` |
| 11 | La carte repérait un café par son nom d'URL, qui peut exister dans deux villes | Lu | elle utilise l'identifiant, `src/pages/[lang]/carte.astro:53` |
| 12 | Deux villes de pays différents pouvaient partager le même nom d'URL et mélanger les progressions | Lu | unicité en base, migration `0018_cities_slug.sql` |
| 13 | La configuration annonçait l'allemand et oubliait l'espagnol | Lu | `src/lib/i18n.ts` : fr, nl, en, es ; seul le français est publié |
| 14 | Aucune vérification automatique du site avant une fusion | Lu | `.github/workflows/web.yml` |
| 15 | Dix cafés, dont trois publiés, n'existaient que dans la base en ligne : le dépôt ne pouvait pas reconstruire le guide | Reproduit | `migrations/seed/liege-osm-import.sql` |
| 16 | L'icône d'un bouton s'écrasait à zéro quand la place manquait | Reproduit | `src/styles/tokens.css`, règle `.btn > .icon` |
| 17 | À 320 px, un long bouton élargissait la boutique ou sortait de son cadre dans « Moi » | Reproduit | le libellé passe à la ligne sous 350 px |
| 18 | Dates des passages trop claires dans « Moi » (contraste) | Mesuré avec axe | Tomate foncée, prévue pour le texte |
| 19 | Champs du journal à 15 px sur tablette : l'iPad zoome à la saisie | Mesuré | 16 px partout |
| 20 | Un membre sans nom ni pseudo voyait un profil sans titre | Reproduit | `src/pages/[lang]/profil.astro:39` |

Rien n'a changé dans le barème, les règles d'attribution, les conditions des partenaires ni les données déjà acquises.

## 3. Ce qui était déjà bon

- Échange d'un bon : stock, débit, bon et sticker partent dans une seule transaction (`src/domain/shop.ts:50`). Testé avec deux échanges simultanés sur le dernier bon.
- Photo de visite : réservée à son auteur et revérifiée à chaque affichage (`src/pages/api/visits/[id]/photo.ts`).
- Origine des requêtes : contrôlée pour toute écriture, JSON compris (`src/middleware.ts`).
- Préchargement : il n'attribue aucun sticker et ne compte aucun jour d'activité.
- Secrets : aucun fichier de clé ni `.dev.vars` dans l'historique Git ; une recherche par motifs dans les fichiers suivis ne trouve aucune clé.

## 4. Mesures

### Site en ligne, invité, avant cette série

Médiane de plusieurs passages. LCP simulé en laboratoire : 4G lente, processeur ralenti quatre fois, Chromium. Ce ne sont pas des mesures de terrain.

| Page | Première réponse | LCP | CLS |
|---|---|---|---|
| Accueil | 214 ms | 1 104 ms | 0 |
| Explorer | 198 ms | 1 012 ms | 0 |
| Carte | 199 ms | 3 336 ms | 0 |
| Liège | 245 ms | 1 092 ms | 0 |
| Fiche café | 305 ms | 1 116 ms | 0 |
| Boutique | 114 ms | 852 ms | 0 |

La carte est la seule au-dessus de 2,5 s : elle charge 290 Ko de MapLibre.

### Requêtes en base pour un membre, en local

| Page | Avant | Après |
|---|---|---|
| Accueil | 21 | 16 |
| Ville | 17 | 14 |
| Fiche café | 40 | 35 |
| Passeport | 23 | 19 |
| Planche | 19 | 15 |
| Portefeuille | 15 | 13 |
| Moi | 22 | 18 |
| Journal | 5 | 7 |
| Explorer, carte, boutique, classement | 14, 10, 8, 8 | inchangé |

Le journal fait deux requêtes de plus, mais lit 30 visites au lieu de toutes. Avec 412 visites fictives : 97 ms et 1 960 Ko avant, 27 ms et 253 Ko après.

### Tenue à l'échelle

Base jetable : 5 villes fictives de 200 cafés, un membre à 36 passages, serveur de développement local. Poids avant compression.

| Page | 37 cafés | 1 000 cafés |
|---|---|---|
| Accueil | 33 ms, 144 Ko | 37 ms, 258 Ko |
| Explorer | 22 ms, 170 Ko | 81 ms, 1 439 Ko |
| Carte | 21 ms, 175 Ko | 58 ms, 1 897 Ko |
| Ville | 27 ms, 303 Ko | 37 ms, 694 Ko |
| Fiche café | 26 ms, 183 Ko | 39 ms, 183 Ko |
| `api/cafes.json` | 15 ms, 29 Ko | 41 ms, 351 Ko |

Aucune page n'échoue et la base suit. La limite est le poids d'Explorer et de la carte, qui envoient tous les cafés. Seuil proposé : passer à un chargement par ville vers 300 cafés, soit environ 500 Ko.

**Pas mesuré :** un membre connecté sur le site en ligne, un vrai iPhone, l'INP et les lignes lues par requête.

## 5. Tests

- Unitaires et intégration : 563, tous verts.
- Navigateur : parcours détaillés en mode mobile et app (Chromium), dix écrans principaux, connecté, dans le moteur de Safari, sur ordinateur, sur tablette et à 320 px.
- Accessibilité : 14 écrans passés à axe (WCAG 2.2 AA) à 390 et 1 280 px ; un seul défaut trouvé, corrigé (n° 18).
- Les comptes de test sont fabriqués sur place par `scripts/e2e-prepare.ts`. Sur GitHub, l'absence de ces comptes fait échouer la vérification au lieu de sauter les tests.
- Absents : vraie WebView iOS et Android, affichage du cache public, restauration d'une sauvegarde.

## 6. Points ouverts

**Demandent une décision**

1. **Conditions d'un bon.** Titre, texte, coût, date de fin et code comptoir sont lus dans l'offre actuelle (`src/domain/shop.ts:92`). Modifier une offre modifie donc les bons déjà échangés. Proposition : figer ces conditions pour les nouveaux bons.
2. **Bons à code comptoir.** Ils ne passent jamais à « utilisé », car le site ne peut pas le savoir. L'écran dit maintenant « À présenter au comptoir ».
3. **Cache des pages publiques.** Méthode prête dans `docs/activer-le-cache-des-pages.md`, jamais exécutée. Une fois actif, toutes les requêtes du Worker sont facturées, fichiers statiques compris.
4. **Stockage des photos.** Le développement et la production désignent le même espace dans `wrangler.jsonc`. En local, les écritures restent sur la machine ; le risque vient d'une commande lancée à distance avec la configuration de développement.
5. **Stickers mystère.** Leurs critères se lisent dans le dépôt public. Une vraie confidentialité ne vaudrait que pour de futurs stickers, avec des règles stockées hors du dépôt.

**Connus, sans urgence**

- La quête peut changer si un café est publié en cours de semaine (`src/domain/quests.ts:4`). La prime déjà versée reste acquise.
- Les limites par minute sont propres à chaque machine de Cloudflare : elles freinent un abus, elles ne le bloquent pas.
- `npm audit` signale 10 alertes, dont 2 élevées, dans des outils tirés par Astro et drizzle-kit (`svgo`, `esbuild`). La correction automatique imposerait de revenir à d'anciennes versions : à reprendre avec leurs prochaines mises à jour.
- La fiche café vérifie la présence de l'image de partage à chaque visite d'invité (`src/pages/[lang]/[pays]/[ville]/[cafe].astro:47`).
- Explorer et la carte envoient tous les cafés : voir le seuil proposé plus haut.

## 7. Mise en ligne de cette série

Deux migrations, qui ajoutent seulement des index : `0017_visits_cafe.sql` et `0018_cities_slug.sql`. À appliquer avant le déploiement (`npm run db:migrate:prod`). Retour arrière : redéployer la version précédente ; les index peuvent rester, l'ancien code fonctionne avec.
