# Gérer le guide en discutant

Mode d'emploi de `wc`, la commande unique de gestion. La base de production est la seule source de vérité : une correction faite ici est en ligne tout de suite, sans PR ni déploiement. Conception : [gestion conversationnelle](superpowers/specs/2026-12-24-gestion-conversationnelle-design.md).

## Le principe

1. **Simuler.** Sans option, la commande montre avant et après, les pages touchées, les effets et les avertissements. Elle n'écrit rien.
2. **Montrer** le résultat à Quentin, en français simple.
3. **Appliquer.** Opération simple : `--apply`. Opération sensible : `confirmer <code>`, seulement après son oui, avec le code de la simulation et la même commande au complet.

Une seule porte pour toute opération sensible : `npx tsx scripts/wc.ts confirmer`. C'est elle que Claude Code fait valider par Quentin. La simulation donne la ligne exacte à lancer (`confirmer`). La page Gestion a sa propre confirmation : Quentin y décide lui-même, connecté.

Le code ne vaut que pour cette opération, ces valeurs et l'état lu. Il dépend aussi de la base visée et des avertissements affichés. Si la fiche a changé, ou si un gérant l'a reprise, il faut refaire la simulation. Il ne prouve pas que Quentin a dit oui : ne jamais le recopier sans ce oui.

Sans `--env prod`, tout se passe dans la base locale. En production, une commande d'écriture ne part que d'un dossier identique à `main` sur GitHub : ni retard, ni commit non fusionné, ni fichier modifié.

```bash
npx tsx scripts/wc.ts cafe champ --cafe <slug> --champ telephone --valeur "+32 4 000 00 00" --env prod
```

```bash
npx tsx scripts/wc.ts confirmer <code> cafe statut --cafe <slug> --statut temp_closed --env prod
```

## Les opérations

| Commande | Options | Sensible |
|---|---|---|
| `cafe chercher` | `--q` (nom, rue ou quartier) | lecture |
| `cafe voir` | `--cafe` : la fiche entière, l'âge des horaires et ce qui manque | lecture |
| `offre voir` | `--cafe`, `--statut` : prix, stock, dates, bons échangés et encore à utiliser | lecture |
| `audit priorites` | aucune : les cinq actions de la semaine | lecture |
| `audit voir` | `--type` : le compte par sujet, ou le détail d'un sujet | lecture |
| `sticker voir` | `--sticker`, `--membre` : la règle, la cible, et l'avancement d'un membre | lecture |
| `ville voir` | `--ville` : quartiers, cafés, stickers et dessins | lecture |
| `quete voir` | `--membre` : la quête de la semaine | lecture |
| `notification voir` | `--cafe` : ce que l'iPhone reçoit, et pourquoi il se tairait | lecture |
| `cafe creer` | `--ville`, `--nom`, `--adresse`, `--cp`, `--lat`, `--lon`, `--source`, puis `--quartier`, `--site`, `--instagram`, `--facebook`, `--telephone`, `--texte`, `--slug`, `--distinct oui` | si un doublon est possible |
| `cafe champ` | `--cafe`, `--champ` (nom, site, instagram, facebook, telephone, texte), `--valeur` | le nom d'une fiche affichée |
| `cafe statut` | `--cafe`, `--statut` (draft, to_verify, published, temp_closed, closed) | oui |
| `cafe horaires` | `--cafe`, `--jours`, `--source` | non |
| `cafe date` | `--cafe`, `--date`, puis `--ferme oui`, `--heures` ou `--retirer oui`, `--source` | non |
| `cafe pastille` | `--cafe`, `--pastille`, `--valeur` (oui, non), `--source` | non |
| `cafe quartier` | `--cafe`, `--quartier`, `--nouveau oui` | nouveau quartier, ou page de quartier qui disparaît |
| `cafe demenager` | `--cafe`, `--adresse`, `--cp`, `--lat`, `--lon`, `--source`, `--quartier` | oui |
| `cafe enseigne` | `--cafe`, `--enseigne`, `--nom`, ou `--retirer oui` | oui |
| `cafe institution` | `--cafe`, `--valeur`, `--raison` (interne, jamais affichée) | oui |
| `cafe chouchou` | `--cafe`, `--valeur` (non retire le badge calculé), `--raison` | oui |
| `cafe google` | `--cafe`, `--place` (trouvé par `match-place`) | oui |
| `photo ajouter` | `--cafe`, `--fichier`, `--credit`, `--droits` (quentin, cafe, publiee), `--source`, `--description`, `--couverture oui` | non |
| `photo ordre` | `--cafe`, `--photos` (toutes, la couverture d'abord) | non |
| `photo cadrer` | `--photo`, `--x`, `--y` (0 à 1, le point à garder dans le cadre) | non |
| `photo credit` | `--photo`, `--credit`, `--source`, `--droits`, `--description` | non |
| `photo masquer`, `photo retablir` | `--photo` | non |
| `photo effacer` | `--photo` | oui, irréversible |
| `offre creer` | `--cafe`, `--titre`, `--prix`, `--stock`, `--description`, `--debut`, `--fin` (comprise), `--validite`, `--delai`, `--statut` | oui |
| `offre corriger` | `--offre`, `--titre`, `--description` | oui |
| `offre statut` | `--offre`, `--statut` (draft, active, archived) | oui |
| `audit ignorer` | `--cle`, `--raison` | non |
| `annuler` | `--id` (donné par `historique`) | comme l'opération annulée |
| `historique` | `--cafe`, `--limite` (1 à 90, 20 par défaut) | lecture |

Une fiche tenue par son gérant rend toute modification sensible. Le gérant doit être prévenu. Si un gérant arrive ou part entre la préparation et l'écriture, la transaction s'arrête et rien n'est écrit. Même règle pour valider ou annuler une contribution.

Les autres gestes passent encore par `scripts/ops/`, en attendant leur lot : ils écrivent leur ligne d'historique juste après la modification, pas dans la même transaction, et ne s'annulent pas ici. Lancés seuls, ils montrent les valeurs actuelles qui seraient remplacées, gérant compris, et n'écrivent rien. Leur code n'est pas encore à usage unique : il tombe quand ces valeurs changent. Ils s'exécutent par la même porte :

```bash
npx tsx scripts/wc.ts confirmer <code> set-role --email <adresse> --role editor --env prod
```

- **À confirmer** : `contributions` (toute décision), `decide-claim`, `decide-edit`, `decide-report`, `exclude-member`, `media-variants --delete` (toutes les variantes d'un coup), `scc-backfill`, `set-role`, `stickers-manquants`.
- **Simulation seule** : `set-status` et `publish-cafe`, raccourcis de `cafe statut`.
- **Sans confirmation** : `media-variants` sans `--delete` (copies des photos, refaites à volonté) et `match-place` (cherche, ne compte que ses appels).
- **Hors du socle** : `qr-cafe` lit seulement. `db:migrate:prod` et `deploy` exigent aussi un dossier identique à `main`, et gardent leur propre accord.

## Les fiches

- `--jours` : `"lun-ven 08:00-18:00; sam 09:00-12:00,13:30-17:00; dim fermé"`. Un jour non cité ne change pas. Deux créneaux par jour au plus ; le dernier peut passer minuit.
- `--source` : l'adresse web vérifiée. Sans adresse web (appel, visite), quelques mots suffisent : la fiche renvoie alors vers la méthode.
- Une date passée est refusée. La note d'un gérant reste sur la fiche et n'entre jamais dans l'historique ; lui seul retire une date qu'il a posée.
- Un déménagement garde la page, le QR code, les visites et les avis. La simulation donne un lien vers la carte : vérifier la position avant l'accord.
- Une opération vise un seul café. Au-delà de cinq fiches pour une même demande, montrer la liste à Quentin et attendre son oui. Exception validée le 25/12/2026 : les horaires d'un jour férié annoncés officiellement par les cafés, avec leur source ; une fiche tenue par son gérant garde sa confirmation.
- `npx tsx scripts/ops/copie-locale.ts` recopie le guide de production dans la base locale, pour essayer sur les vraies fiches : aucun membre, gérant ni offre, et sans les fichiers des photos.

## Un café qui n'est pas encore au guide

- `cafe creer` prépare un brouillon : aucune page, aucune progression. Horaires, pastilles et photos s'ajoutent ensuite avec les commandes habituelles.
- Un nom proche, la même adresse, le même téléphone, le même site ou compte arrêtent la préparation. `--distinct oui` seulement si Quentin confirme que c'est un autre café.
- Le slug fait l'adresse de la page et ne change plus.
- Un brouillon ne se supprime pas : il reste invisible. Ne pas le « fermer » : une fiche fermée a une page. Un nom mal écrit se corrige avec `cafe champ`, le slug reste.

## Les offres

- Prix, stock et dates engagent les bons échangés : ils ne changent pas. Arrêter l'offre (`archived`) et en créer une autre. Les bons déjà échangés restent valables.
- Règles d'une nouvelle offre (décidées le 25/12/2026) : un bon à utiliser à la fois, valable `--validite` jours (30), puis `--delai` jours (30) avant d'en reprendre un, compté depuis l'échange, même si le bon a servi tout de suite. `--delai vie` : une seule fois par membre. Rien n'est rendu à l'expiration, le sticker reste acquis. À convenir avec le café avant de créer l'offre.
- Les jours sont entiers, heure belge : pris le 25 décembre pour 30 jours, le bon sert jusqu'au 24 janvier compris et se reprend le 25.
- `--delai` ne peut pas être plus court que `--validite`. Le texte et l'échéance d'un bon sont figés à l'échange : corriger l'offre ne change que les bons suivants. Le code du comptoir reste celui de l'offre, pour qu'il marche à la caisse.
- Les offres créées avant ces règles gardent les leurs : le bon expire avec l'offre et se reprend sans limite.
- `--fin` est comprise : la vente s'arrête à minuit, heure belge, à la fin de ce jour. Les bons déjà pris gardent leur échéance.
- Une offre créée ne s'annule pas, elle s'arrête.

## Les sélections de l'Accueil

Elles se gèrent sur le site, pas avec `wc` : Moi, Club, Gestion, Sélections. Sans rien faire, chaque ville garde un thème automatique qui change le lundi.

- **Dossier** : un thème, avec deux adresses épinglées au plus et des adresses écartées ; ou un dossier libre de 2 à 12 adresses de la ville. Rien ne change sur les fiches ni dans leur classement.
- **Dates** : à l'heure de la ville, début inclus, fin exclue. Une seule sélection à la fois par ville. Un créneau pris est refusé, avec un créneau libre à reprendre ; rien n'est jamais écrasé. Sans fin, la sélection reste jusqu'à son retrait.
- **Aperçu** : les rubriques de l'Accueil en réduit, dans leur ordre réel, avant, pendant et après, pour un invité, un membre et un membre avec un bon qui finit. Les rappels montrés sont des exemples. Rien n'est enregistré, un brouillon ne sort jamais.
- **Mettre en avant** : la sélection passe juste sous la une, avant le rappel du passeport. Un bon qui finit reste devant.
- **Retirer** : le choix automatique revient aussitôt. Une sélection retirée ou terminée ne repart pas : la dupliquer.
- La une passe d'abord : le jour où elle montre une adresse du dossier, il doit en rester deux autres avec photo, sinon l'Accueil garde son choix automatique. L'aperçu prévient.
- Chaque geste demande une connexion de moins de 24 h et reste dans l'Historique.

## Les photos

Un lot de photos validées de Quentin suit `docs/photos.md` (réception, tri, couverture, vérification).

- `--fichier` accepte JPEG, PNG, WebP et HEIC (iPhone). La position GPS est effacée. L'original est gardé dans le stockage, jamais servi ; le site reçoit une version WebP et ses tailles. `--empreinte` se calcule toute seule.
- Le même fichier ajouté deux fois au même café ne crée pas de doublon. Une coupure se rattrape en relançant la commande, qui renvoie aussi un fichier manquant.
- Droits inconnus : pas de publication. `--source` est requis, sauf pour une photo de Quentin.
- `photo masquer` se défait, `photo effacer` jamais : tous les fichiers partent. Après une coupure, relancer `photo effacer` finit le ménage.
- `annuler` un ajout retire la photo mais laisse ses fichiers, jamais servis, pour pouvoir la remettre. Pour tout supprimer : `photo effacer`, sans annuler l'ajout avant.
- La photo d'un membre garde son crédit et ne revient que par sa proposition.

## Stickers, quêtes et notifications

- Une règle se lit, elle ne se change pas ici : toute règle nouvelle ou modifiée est du code, avec tests et accord de Quentin.
- Les stickers secrets ne s'expliquent pas. `sticker voir` ne les connaît pas.
- `--membre` attend l'identifiant ou l'e-mail que Quentin donne lui-même. Ni nom ni e-mail ne ressort, et rien de tout ça ne va dans le dépôt, une issue ou une PR.
- `aAttribuer` : la règle est remplie, mais le sticker n'est pas encore au passeport. Il arrive seul à la prochaine visite ajoutée ou à l'ouverture du passeport. Pour ne pas attendre : `stickers-manquants`, avec ou sans `--membre`, à confirmer. Ses woffees suivent, une seule fois. Rien n'est jamais retiré. Le membre perd l'animation d'ouverture : si rien ne presse, le laisser ouvrir son passeport. Un sticker secret déjà mérité peut arriver en même temps, sans être détaillé. La ligne à confirmer cache le membre : remettre le sien à la place de `<membre>`.
- La quête de la semaine se calcule pour chaque passeport. Sans `--membre`, c'est celle d'un nouveau membre.
- Les notifications de proximité sont créées par l'iPhone : `notification voir` dit ce qu'il reçoit, jamais s'il a sonné. La suite du diagnostic se fait sur le téléphone (`docs/notifications.md`).

## Le contrôle qualité

`audit voir` relit tout le guide, sans rien écrire. L'ordre est toujours le même : ce qui trompe un visiteur, ce que quelqu'un attend, ce qui bloque la progression, les fiches incomplètes, les améliorations. À rang égal, le plus rapide d'abord.

`npx tsx scripts/ops/rapport.ts --env prod` ajoute les liens, les fichiers des photos, des chiffres anonymes et la comparaison avec le rapport précédent. Il range tout dans `~/.wheres-coffee/rapports`, avec une copie des tables éditoriales, sans membre. Un groupe de moins de cinq membres reste masqué.

- Un lien n'est dit cassé qu'après deux essais. Un site qui refuse les robots est « non vérifiable ». Le rapport donne en entier les liens cassés et les fichiers manquants (`aReparer`) : `audit voir` ne les lit pas. Un fichier manquant se répare, il ne s'ignore pas.
- `audit ignorer` accepte une anomalie, par exemple « ce café n'a pas de site ». Elle revient si la donnée change. `annuler` la fait revenir tout de suite.

## Mise en ligne d'une migration

1. Sauvegarde privée hors du dépôt : `npx wrangler d1 export DB --remote --env production --output ~/.wheres-coffee/sauvegardes/<nom>.sql`. Elle contient des données de membres : la supprimer après 30 jours, en prévenant Quentin avant.
2. Essai sur une copie locale, puis `node scripts/ops/empreinte.mjs <base> <référence>` avant et après.
3. Migration, déploiement, puis, pour la 0020, rejouer ses deux dernières requêtes : l'ancien code a pu copier un texte de membre ou de gérant entre les deux. Même chose après un retour à une version précédente.

`npm run deploy` refuse de partir si une migration attend en production. Ne pas exporter la base pendant un contrôle des pages : elle ne répond plus pendant l'export, et le site renvoie une panne passagère (503).

## Annuler

```bash
npx tsx scripts/wc.ts historique --cafe <slug> --env prod
```

`annuler` remet l'état d'avant pour les seules données touchées. Si la fiche a changé depuis, il refuse et montre les deux versions. Il refuse aussi si une opération plus récente a touché la même donnée, même quand la valeur est revenue à l'identique. L'annulation est elle-même annulable.

- Une ligne plus ancienne que le moteur ne garde pas l'état d'avant : elle ne s'annule pas ici.
- Une contribution validée s'annule depuis la page Gestion ou avec `scripts/ops/contributions.ts undo`. Sa photo quitte la fiche tout de suite et peut revenir pendant 90 jours.
- La date de première publication d'un café ne revient jamais en arrière.

## Ce que l'historique ne contient jamais

Le mot libre d'un membre, le nom de son crédit photo, son e-mail. Ils restent dans sa proposition, qui part avec son compte. Les contributions n'y copient pas non plus la note d'un gérant sur une date particulière.

## Ajouter une opération

L'écrire dans `src/domain/ops/`, l'ajouter à `OPERATIONS` et à ce tableau. Elle rend des lignes « avant / après » ; le moteur s'occupe du contrôle, de l'écriture, de l'historique et de l'annulation. `tests/unit/ops-docs.test.ts` refuse une opération absente d'ici.
