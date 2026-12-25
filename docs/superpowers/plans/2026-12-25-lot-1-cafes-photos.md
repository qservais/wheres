# Lot 1 : cafés et photos, plan de réalisation

> **Pour les agents :** compétence requise `superpowers:executing-plans` ou `superpowers:subagent-driven-development`, tâche par tâche. Les cases suivent l'avancement.

**But :** tenir les fiches des cafés et leurs photos en discutant, avec simulation, historique et annulation.

**Architecture :** de nouvelles opérations dans le moteur du lot 0 (`src/domain/ops/`). Le traitement d'image reste sur le Mac, dans `scripts/`. Les fichiers partent d'abord dans le stockage, sous un nom neuf ; la base décide ensuite de ce qui est visible.

**Outils :** Drizzle et D1, R2, `sharp` 0.x déjà installé, `sips` (macOS) pour le HEIC, Playwright pour l'image de partage. Aucune dépendance nouvelle.

**Conception :** [gestion conversationnelle](../specs/2026-12-24-gestion-conversationnelle-design.md), § 4, 5.1, 5.3, 10, 12 et 13.

## Règles valables partout

- Toute écriture passe par `execute` : contrôle de l'état lu, gérant (`held`), historique et annulation dans la même transaction.
- Une fiche tenue par son gérant rend tout sensible. Plus de 5 fiches à la fois : sensible.
- Jamais dans l'historique : mot libre ou crédit d'un membre, note d'un gérant.
- Images publiques en WebP qualité 90, puis 320, 480, 640 et 1080 px, et l'image de partage. Position GPS toujours retirée.
- Origine des droits inconnue : pas de publication.
- Aucun build TestFlight. Rien dans `mobile/`.
- Migration de production : accord explicite de Quentin.

## Vérifié avant de commencer (25/12/2026)

- Le stockage des photos n'a aucun accès public direct : adresse `r2.dev` désactivée, aucun domaine relié. Le site ne sert que `cafes/…` et seulement une photo active. `originals/` peut donc vivre dans le même espace.
- `sharp` ne lit pas le HEIC sur ce Mac (AVIF seulement) : `sips` le convertit avant.
- L'adresse d'une photo change avec sa date de relevé (`?v=`). Un nouveau cadrage doit la faire changer aussi, sinon l'ancienne image de partage reste un an en cache.

## Points à surveiller

1. Photo d'un membre : son crédit ne doit entrer dans aucun `avant` ou `après`.
2. Date particulière posée par un gérant : sa note ne doit pas être recopiée, ni perdue.
3. Import interrompu entre le stockage et la base : aucun fichier visible, et relancer reprend sans doublon.
4. Couverture masquée : la suivante prend sa place, sans trou de position ; rétablir la remet à sa place.
5. Deux créneaux par jour, fermeture après minuit, jour fermé : mêmes règles que l'espace gérant (`checkSlots`).

## Découpage : deux PR, chacune utilisable seule

| PR | Contenu | Migration | Mise en ligne |
|---|---|---|---|
| **1a. Photos** | tâches 1 à 6 | 0021 | oui |
| **1b. Fiches cafés** | tâches 7 à 12 | non | oui, pour les règles partagées |

Les photos passent d'abord : aujourd'hui, en ajouter une demande une écriture directe en production, sans historique.

---

## PR 1a : photos

### Tâche 1. Colonnes des photos
**Fichiers :** `src/db/schema.ts`, `migrations/0021_photos.sql`, `tests/integration/migrations.test.ts` s'il existe, sinon `tests/integration/ops-photos.test.ts`.
**Produit :** `cafe_media.focal_x`, `focal_y` (réel de 0 à 1, facultatifs), `rights` (`quentin` | `cafe_transmise` | `cafe_publiee` | `membre`, facultatif), `original_key`, `file_hash` (facultatifs) ; index unique `(cafe_id, file_hash)`.
- [ ] Test : la migration laisse les photos existantes identiques, toutes les nouvelles colonnes vides.
- [ ] Migration additive seulement. Les photos actuelles gardent `rights` vide : « à compléter », sans effet sur le site.
- [ ] La PR 85 (couronnes) prend un numéro libre après celle-ci.

### Tâche 2. Préparer un fichier sur le Mac
**Fichiers :** `scripts/photos/preparer.ts`, `tests/unit/photo-preparer.test.ts`.
**Produit :** `preparer(fichier: string): Promise<{ hash: string; original: Buffer; publique: Buffer; largeur: number; hauteur: number }>`
- [ ] Tests : une photo couchée sort debout ; aucune donnée GPS dans `original` ni `publique` ; le même fichier donne le même `hash` ; un fichier qui n'est pas une image est refusé ; moins de 640 px de large : avertissement, pas de refus.
- [ ] HEIC : conversion par `sips` dans un dossier temporaire, effacé ensuite.
- [ ] Extraire de `media-variants.ts` la fabrication des tailles, pour qu'import et rattrapage partagent le même code.

### Tâche 3. `photo ajouter`
**Fichiers :** `src/domain/ops/photos.ts`, `scripts/wc.ts`, `tests/integration/ops-photos.test.ts`.
**Produit :** `photo ajouter --cafe <slug> --fichier <chemin> --credit "…" --source <url> --droits <origine> [--description "…"] [--couverture]`
- [ ] Tests : simuler n'écrit ni fichier ni ligne ; relancer retrouve la photo par son `hash` ; sans `--droits`, refus ; `--droits membre`, refus et renvoi vers les contributions ; base en échec après l'envoi des fichiers, rien n'est visible ; annuler masque la photo, les fichiers restent.
- [ ] Ordre d'écriture : `originals/<café>/<hash>`, version publique, tailles, image de partage, puis la base.
- [ ] Sans `--couverture`, la photo se place à la fin. Avec, l'ancienne couverture passe deuxième.

### Tâche 4. `photo ordre`, `photo masquer`, `photo retablir`, `photo credit`
**Fichiers :** les mêmes.
**Produit :** `photo ordre --cafe <slug> --photos <id>,<id>…` (toutes les photos actives, sinon refus), `photo masquer --photo <id>`, `photo retablir --photo <id>`, `photo credit --photo <id> [--credit "…"] [--source <url>] [--droits <origine>] [--description "…"]`.
- [ ] Tests : positions de 0 à n sans trou ni doublon ; masquée : `/media/` répond 404 pour la photo, ses tailles et le partage ; rétablie : même place, mêmes fichiers ; photo dont les fichiers ont disparu : refus de la rétablir ; crédit d'une photo de membre : refus.
- [ ] Une photo retirée par le compte d'un membre ne se rétablit jamais.

### Tâche 5. `photo cadrer` et son effet sur le site
**Fichiers :** `src/domain/cafes.ts` (`Photo`, `photoUrl`), `CafeCard.astro`, `CafeGallery.astro`, `carte.astro`, `remplir.astro`, `scripts/og-card.ts`, `media-variants.ts`.
**Produit :** `photo cadrer --photo <id> --x 0..1 --y 0..1` ; `Photo.focal: { x: number; y: number } | null`.
- [ ] Tests : sans point focal, le rendu est identique à aujourd'hui ; avec, `object-position` suit ; l'adresse de l'image de partage change et l'image est refaite.
- [ ] Contrôle visuel dans WebKit : carte, fiche, plan, remplissage du passeport, sur téléphone et ordinateur.
- [ ] Prévenir que l'app affiche ces pages telles quelles : aucun build nécessaire.

### Tâche 6. `photo effacer`, reprise de l'existant, mode d'emploi
**Fichiers :** `src/domain/ops/photos.ts`, `scripts/ops/remove-media.ts` (retiré), `docs/gestion.md`, `.claude/skills/wc-photos/SKILL.md`.
- [ ] `photo effacer --photo <id>` : sensible, irréversible, emporte original et versions. Pas d'annulation : la simulation le dit.
- [ ] Pour les photos actives, la version publique devient l'original de référence. Liste montrée avant, rien n'est réécrit.
- [ ] Les cinq photos de Slow Now, ajoutées hors historique, reçoivent leurs droits et le crédit choisi par Quentin.
- [ ] Skill `wc-photos` : importer, vérifier l'image avant de proposer, demander l'origine des droits, montrer, appliquer.

---

## PR 1b : fiches cafés

### Tâche 7. Chercher et voir
**Fichiers :** `src/domain/ops/lecture.ts`, `scripts/wc.ts`.
**Produit :** `cafe chercher --q "…"`, `cafe voir --cafe <slug>` : champs, horaires avec leur âge, dates à venir, photos, sources, gérant, contributions en attente, et ce qui manque. Lecture seule.
- [ ] Tests : plusieurs cafés possibles, tous listés ; horaires de plus de 90 jours signalés ; aucun e-mail ni mot de membre dans la sortie.

### Tâche 8. `cafe horaires`
**Produit :** `cafe horaires --cafe <slug> --jours "lun-ven 08:00-18:00; sam 09:00-12:00,13:30-17:00; dim fermé" --source "…"`
- [ ] Tests : seuls les jours cités changent ; deux créneaux ; fermeture après minuit ; chevauchement refusé ; source et date de vérification écrites ; annuler rend les lignes exactes ; format 24 h.
- [ ] Reprendre `checkSlots` et la lecture d'heure existante (`toTime`).

### Tâche 9. `cafe date`
**Produit :** `cafe date --cafe <slug> --date AAAA-MM-JJ (--ferme | --heures 10:00-16:00 | --retirer) --source "…"`
- [ ] Une seule ligne par date : modifier la ligne en place, sans toucher à sa note.
- [ ] Tests : date passée refusée ; la note d'un gérant n'apparaît ni dans l'historique ni dans la simulation, et elle reste sur la fiche ; `--retirer` sur une date posée par un gérant est refusé.

### Tâche 10. Déménagement, quartier, pastilles
**Produit :** `cafe demenager --cafe <slug> --adresse "…" --cp <code> --lat … --lon … --source "…"` (sensible), `cafe quartier --cafes <slug>,… --quartier "…"` (sensible si le quartier est nouveau ou au-delà de 5 fiches), `cafe pastille --cafe <slug> --pastille <attribut> --valeur oui|non --source "…"`.
- [ ] Tests : adresse de page, identifiant et visites inchangés ; position hors de la ville refusée ; quartier inconnu refusé sans `--nouveau`.
- [ ] La position est montrée sur la carte avant l'accord.

### Tâche 11. Les commandes historiques des cafés rejoignent le moteur
**Fichiers :** `set-quartier`, `set-cafe-group`, `set-institution`, `suppress-popular`, `confirm-place`.
- [ ] Même transaction, code à usage unique (`op_key`) et annulation pour chacune.
- [ ] `confirm-place` garde aussi `matched_at` dans l'aperçu.
- [ ] Test commun, de bout en bout, sur une base d'essai : seule, la commande n'écrit rien ; code faux, périmé ou déjà servi, elle refuse ; bon code, elle écrit une fois.
- [ ] Sortir ces commandes de `A_CONFIRMER`.

### Tâche 12. Copie locale, skill, mise à jour des documents
**Fichiers :** `scripts/ops/copie-locale.ts`, `.claude/skills/wc-gerer/SKILL.md`, `docs/gestion.md`, `docs/PROJECT-STATUS.md`.
- [ ] La copie lit la production et n'écrit que la base locale : villes, cafés, horaires, dates, photos, sources, enseignes, sélections. Aucun membre, gérant, offre échangée ni auteur de date.
- [ ] Test : une liste fermée de tables et de colonnes ; une table de membres la fait échouer.
- [ ] Skill `wc-gerer` : simuler, montrer en français simple, appliquer après la règle prévue, demander en cas de doute.

---

## Contrôles avant chaque PR

Tous les tests, les types, le build de production, le contrôle du dépôt public, puis un essai sur la copie locale : une modification, une opération sensible, une annulation. Revue par un agent indépendant avant fusion ; ses points non bloquants vont dans les issues GitHub.

## Pas dans ce lot

Préparer une fiche depuis un lien, offres et limites des quartiers (lot 2) ; audit et rapport (lot 3) ; renommer un quartier, villes, progression (lot 4) ; fusion de deux fiches qui ont des visites ; interface de cadrage dans la page Gestion ; aperçu enrichi des avis signalés (`reviewState`), avec les contributions du lot 2.
