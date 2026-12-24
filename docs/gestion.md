# Gérer le guide en discutant

Mode d'emploi de `wc`, la commande unique de gestion. La base de production est la seule source de vérité : une correction faite ici est en ligne tout de suite, sans PR ni déploiement. Conception : [gestion conversationnelle](superpowers/specs/2026-12-24-gestion-conversationnelle-design.md).

## Le principe

1. **Simuler.** Sans option, la commande montre avant et après, les pages touchées, les effets et les avertissements. Elle n'écrit rien.
2. **Montrer** le résultat à Quentin, en français simple.
3. **Appliquer.** Opération simple : `--apply`. Opération sensible : `confirmer <code>`, seulement après son oui, avec le code de la simulation et la même commande au complet.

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
| `cafe champ` | `--cafe`, `--champ` (site, instagram, facebook, telephone, texte), `--valeur` | non |
| `cafe statut` | `--cafe`, `--statut` (draft, to_verify, published, temp_closed, closed) | oui |
| `annuler` | `--id` (donné par `historique`) | comme l'opération annulée |
| `historique` | `--cafe`, `--limite` (1 à 90, 20 par défaut) | lecture |

Une fiche tenue par son gérant rend toute modification sensible. Le gérant doit être prévenu.

Les autres gestes passent encore par `scripts/ops/`, en attendant leur lot : ils écrivent leur ligne d'historique juste après la modification, pas dans la même transaction, et ne s'annulent pas ici. `set-status` et `publish-cafe` y restent en secours, avec la même simulation et le même code (`--code`).

## Mise en ligne d'une migration

1. Sauvegarde privée hors du dépôt : `npx wrangler d1 export DB --remote --env production --output ~/.wheres-coffee/sauvegardes/<nom>.sql`. Elle contient des données de membres : la supprimer après 30 jours, en prévenant Quentin avant.
2. Essai sur une copie locale, puis `node scripts/ops/empreinte.mjs <base> <référence>` avant et après.
3. Migration, déploiement, puis, pour la 0020, rejouer sa dernière requête : l'ancien code a pu copier un texte de membre entre les deux. Même chose après un retour à une version précédente.

## Annuler

```bash
npx tsx scripts/wc.ts historique --cafe <slug> --env prod
```

`annuler` remet l'état d'avant pour les seules données touchées. Si la fiche a changé depuis, il refuse et montre les deux versions. Il refuse aussi si une opération plus récente a touché la même donnée, même quand la valeur est revenue à l'identique. L'annulation est elle-même annulable.

- Une ligne plus ancienne que le moteur ne garde pas l'état d'avant : elle ne s'annule pas ici.
- Une contribution validée s'annule depuis la page Gestion ou avec `scripts/ops/contributions.ts undo`. Sa photo quitte la fiche tout de suite et peut revenir pendant 90 jours.
- La date de première publication d'un café ne revient jamais en arrière.

## Ce que l'historique ne contient jamais

Le mot libre d'un membre, le nom de son crédit photo, son e-mail. Ils restent dans sa proposition, qui part avec son compte.

## Ajouter une opération

L'écrire dans `src/domain/ops/`, l'ajouter à `OPERATIONS` et à ce tableau. Elle rend des lignes « avant / après » ; le moteur s'occupe du contrôle, de l'écriture, de l'historique et de l'annulation. `tests/unit/ops-docs.test.ts` refuse une opération absente d'ici.
