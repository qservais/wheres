# Refonte UX/UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Appliquer les décisions de la refonte : passeport carnet, barre animée, palette sans vert, mascotte habillée, paperwork, carte papier + itinéraire, page Liège rythmée, tutoiement.

**Architecture:** Astro SSR existant. Chaque lot possède ses fichiers (pas de chevauchement). Vague 1 en parallèle (tâches 1 à 5), vague 2 seule (tâche 6), qui balaie tout le texte.

**Tech Stack:** Astro 7.5, CSS (tokens dans `src/styles/tokens.css`), MapLibre, Vitest, Playwright.

**Spec:** `docs/superpowers/specs/2026-12-20-refonte-ux-ui-design.md`

## Global Constraints
- Palette : crème `#F5EDDA`, cobalt `#2044B8`, Tomate `#EC4C2F`, Miel `#F5C232`, Praline `#F3A5BC`. Aucun vert (Cardamome) nulle part.
- Un seul aplat de couleur par écran. Contraste AA. `prefers-reduced-motion` respecté : pas d'animation, juste un fondu.
- Mobile d'abord (360 à 430 px). Captures à 390 px de chaque écran modifié dans `/private/tmp/claude-501/s/618403165218/refonte/<tache>/`.
- Pas de nouvelle dépendance npm. Pas de changement de schéma, d'API ni de route.
- Aucune donnée Google stockée. Rien d'inventé.
- `npx vitest run`, `npx astro check`, `npm run build` et `npx playwright test` restent verts. On réutilise le serveur de dev sur :4321.
- Hook Fact-Forcing Gate : on réessaie en justifiant. On ne le contourne jamais par un script.
- Un commit par tâche, en passant les chemins explicitement : `git commit -- <fichiers>`. On ne fait ni push ni déploiement.

## Review Focus
1. Passeport sans JS ou avec reduced-motion : toutes les pages restent lisibles (fondu ou pile verticale), les intercalaires mènent à la bonne page.
2. Geste de page interrompu (doigt relâché à mi-course) : la page revient à sa place ou termine de tourner, jamais coincée à mi-pli. Le défilement vertical de la page ne doit pas être capturé.
3. Barre : au toucher d'un onglet pendant que la barre est repliée en grain, elle s'ouvre d'abord. Les libellés longs (« Passeport ») tiennent à 360 px.
4. Menu « Y aller » : il se ferme avec Échap, au toucher à l'extérieur et au retour arrière. Les liens partent dans un nouvel onglet avec `rel="noopener"`.
5. Page Liège : une rubrique sans café, ou une rubrique d'un seul café, ne casse pas sa mise en page (pas de carrousel vide).

---

### Task 1: Passeport carnet
**Files :** créer `src/components/PassportBook.astro` et `src/scripts/page-turn.ts` ; modifier `src/pages/[lang]/passport.astro`, `src/components/PassportPage.astro` et `PassportStats.astro` ; créer `tests/e2e/passport-book.spec.ts`.
**Interfaces :** `PassportBook` reçoit `pages: { id: string; label: string; color: 'tomate'|'miel'|'praline'|'cobalt' }[]`, avec un slot nommé par `id`. `page-turn.ts` exporte `initPageTurn(root: HTMLElement): () => void`, qui renvoie la fonction de nettoyage.
- [ ] Test e2e `passport-book.spec.ts` :
  - l'intercalaire « Stickers » rend visible la section `#stickers` ;
  - un glisser de droite à gauche sur la page tourne une page (`aria-current` passe à la page suivante) ;
  - avec `reducedMotion: 'reduce'`, aucune transformation 3D (`transform` de la page = `none`) ;
  - aucun texte « 1/6 ».
- [ ] Le lancer : il échoue.
- [ ] Construire le livre :
  - pages empilées ; la page tournée pivote autour de la reliure en 3 bandes (`rotateY` décroissant de la bande intérieure vers l'extérieure) ; une ombre suit le pli ;
  - pointer events avec `touch-action: pan-y` ; au relâchement, la page tourne au-delà de 40 % de course ou de 0,5 px/ms de vitesse, sinon elle revient ;
  - intercalaires : des `<a href="#id">` sur la tranche droite, couleurs de la DA, qui sortent un peu du bord ;
  - sans JS : pile verticale lisible.
- [ ] Le test e2e passe. Captures : fermé, ouvert, en cours de tour, intercalaires.
- [ ] Commit.

### Task 2: Barre « bulle qui s'étire » + icônes maison
**Files :** modifier `src/components/TabBar.astro` et `public/brand/icons/sprite.svg` (symboles `wc-nav-explore`, `wc-nav-map`, `wc-nav-passport`, `wc-nav-profile`, `wc-nav-visit`, `wc-nav-checkin`) ; modifier `tests/e2e/` si un libellé testé change.
**Interfaces :** les attributs `[data-tabbar]`, `.is-collapsed` et `data-variant` restent inchangés.
- [ ] Test e2e :
  - l'onglet actif a la classe `is-active` et une largeur supérieure à celle d'un onglet inactif ;
  - son libellé est visible, et invisible sur les autres ;
  - tapper un onglet replié ouvre d'abord la barre.
- [ ] Le lancer : il échoue.
- [ ] Animation :
  - la pastille Tomate (texte crème) passe à l'onglet actif en animant la largeur du libellé (`grid-template-columns` `0fr`→`1fr`, 320 ms, `cubic-bezier(.32,.72,0,1)`) ;
  - les inactifs ne montrent que l'icône cobalt ;
  - variante fiche : J'y suis allé reste en Miel quand il est actif ;
  - avec reduced-motion, pas de transition.
- [ ] Icônes :
  - SVG 24×24, trait 2,25 px, `stroke-linecap: round`, `currentColor` ;
  - boussole avec un grain au centre, plan plié avec une punaise, carnet avec un tampon rond, casquette, signet (À visiter), tampon (J'y suis allé) ;
  - planche de contrôle à 24 px et 48 px.
- [ ] Tests verts. Captures : barre ouverte (onglets actifs Explorer et Passeport), barre repliée, barre de la fiche. Commit.

### Task 3: Palette sans vert, mascotte habillée, paperwork
**Files :** modifier `src/styles/tokens.css`, `src/styles/account.css`, `src/components/CafeCard.astro`, `Stamp.astro`, `BadgeStamp.astro`, `Eyelet.astro` et tout fichier qui contient encore `cardamome` / `--cardamome` (sauf ceux des tâches 1, 2, 4 et 5 : les signaler) ; créer `public/brand/mascots/outfits/{explore,visit,shop,empty,passport}.svg` et `src/components/SectionLabel.astro`.
**Interfaces :**
- `SectionLabel` : props `text: string`, `tilt?: number` (défaut -2), `as?: 'h2'|'h3'` (défaut `h2`). C'est une étiquette de papier déchiré (bord en `clip-path` irrégulier, fond crème plus clair, bande de scotch semi-transparente) et le titre est en Bowlby.
- Classes `.state-ok` (fond Miel, texte cobalt) et `.chip-woffee`.
- Mascotte : `<img src="/brand/mascots/outfits/<moment>.svg">`.
- [ ] Test unitaire `tests/unit/palette.test.ts` : un `grep` sur `src/` et `public/brand/` ne trouve ni `cardamome` ni les hex de l'ancien vert (à relever dans `tokens.css` avant de les supprimer).
- [ ] Le lancer : il échoue.
- [ ] Remplacer chaque usage du vert par `.state-ok` ou Miel. Supprimer le token.
- [ ] Mascotte : partir du grain existant (`01-discover.svg`), au trait cobalt dans l'esprit du garçon à la casquette, et dessiner 5 tenues : casquette + carte, tampon, sac, loupe, valise.
- [ ] Brancher `SectionLabel` sur les titres de section de l'accueil, de la fiche, du profil, de la boutique et du classement. Les `h1` restent en Bowlby net.
- [ ] Tests verts. Captures : accueil, fiche, profil, boutique, les 5 tenues. Commit.

### Task 4: Carte papier + menu « Y aller »
**Files :** modifier `src/components/CafeMap.astro` ; créer `src/lib/map-style.ts`, `src/lib/directions.ts`, `src/components/GoThere.astro`, `tests/unit/directions.test.ts` ; insérer `GoThere` dans la popup de `CafeMap` et dans la fiche, juste sous l'adresse (`src/pages/[lang]/[pays]/[ville]/[cafe].astro` : seulement cette insertion).
**Interfaces :**
- `directionsLinks(lat: number, lon: number, name: string): { app: 'google'|'apple'|'waze'|'citymapper'; label: string; href: string }[]`
- `GoThere` : props `lat`, `lon`, `name`.
- `paperStyle(): maplibregl.StyleSpecification`, sur les tuiles déjà utilisées.
- [ ] Test unitaire : `directionsLinks(50.64, 5.57, 'The Cap')` renvoie, dans cet ordre :
  - `https://www.google.com/maps/dir/?api=1&destination=50.64,5.57` ;
  - `https://maps.apple.com/?daddr=50.64,5.57&q=The%20Cap` ;
  - `https://waze.com/ul?ll=50.64,5.57&navigate=yes` ;
  - `https://citymapper.com/directions?endcoord=50.64,5.57&endname=The%20Cap`.
- [ ] Le lancer : il échoue.
- [ ] Coder `directionsLinks`. `GoThere` est un bouton « Y aller » qui ouvre un `<dialog>` ou un popover avec les 4 liens (`target="_blank" rel="noopener"`), fermé par Échap ou un clic à l'extérieur.
- [ ] Style papier :
  - fond crème, rues en cobalt à 0,6–1,2 px, eau `#9DB8E8`, parcs Miel à 35 %, libellés cobalt ;
  - texture de grain (petit SVG en base64) et deux plis en dégradé, en overlay `pointer-events: none` ;
  - marqueurs : tampon rond cobalt pour un café à visiter, Tomate pour un café visité.
- [ ] Tests verts. Captures : carte de Liège, popup avec menu ouvert, bouton sur la fiche. Commit.

### Task 5: Page « Les meilleurs cafés de Liège » rythmée
**Files :** modifier `src/pages/[lang]/[pays]/[ville]/index.astro` ; créer `src/components/rubriques/{RubriqueCards,RubriqueList,RubriqueCarousel,RubriqueStickers}.astro` et `src/lib/rubriques.ts` avec son test `tests/unit/rubriques.test.ts`.
**Interfaces :**
- `rubriqueLayout(envie: string): 'cards'|'list'|'carousel'|'stickers'`
  - coups de cœur et spécialité : `cards` ;
  - télétravail / pour bosser : `list` ;
  - brunch : `carousel` ;
  - torréfacteurs : `stickers` ;
  - tout le reste : `cards`.
- Un composant par format, avec les props `title`, `cafes`, `color`.
- [ ] Test unitaire : il vérifie le mapping ci-dessus, et `rubriqueLayout('inconnue') === 'cards'`.
- [ ] Le lancer : il échoue.
- [ ] Coder le mapping puis les 4 composants :
  - bandeau de couleur par rubrique, en alternant Tomate, Miel, Praline et cobalt ;
  - damier `.checker` entre les rubriques ;
  - titre en `SectionLabel`, s'il est déjà livré par la tâche 3 ; sinon un `h2` qu'on remplacera ensuite ;
  - carrousel en `scroll-snap`, en liste s'il a 2 cafés ou moins ;
  - rubrique vide : on ne l'affiche pas.
- [ ] Tests verts. Captures de la page entière à 390 px. Commit.

### Task 6 (vague 2, après les tâches 1 à 5) : tutoiement, ton barista, sections stériles
**Files :** tout le texte affiché dans `src/` (pages, composants, `src/lib/email.ts`, messages d'API visibles), sauf `mentions-legales.astro`, `confidentialite.astro` et `conditions.astro`, qui restent au vouvoiement ; tests e2e dont les libellés changent.
- [ ] Test unitaire `tests/unit/tone.test.ts` : il cherche `\b(vous|votre|vos)\b` dans `src/` (hors les 3 pages légales) et attend 0 résultat. Il échoue d'abord.
- [ ] Réécrire au tutoiement, ton pote barista : phrases courtes, un peu de vanne, jargon expliqué. Suivre le skill `humanizer`, sans formules d'IA. Ex. : « Tamponné ! Encore 31 comptoirs à faire. »
- [ ] Sections stériles : parcourir accueil, fiche, passeport, profil, boutique, classement et À visiter. Ajouter un élément vivant là où il n'y en a aucun : mascotte en tenue, `SectionLabel`, note au feutre utile ou photo. Respecter un aplat maximum par écran.
- [ ] Tous les tests verts. Captures avant/après des 7 pages. Commit.

### Task 7: Mise en ligne
- [ ] `npm run deploy`. Avec `curl --resolve`, vérifier que les pages accueil, Liège, fiche UTAMU, explore, boutique et llms.txt répondent 200, que `/maillage.json` est du JSON valide et que `/fr/passport/` répond 303.
- [ ] Faire `git push`.
- [ ] Envoyer les captures à Quentin.
