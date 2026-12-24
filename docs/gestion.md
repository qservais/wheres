# Gérer le guide en discutant

Mode d'emploi de `wc`, la commande unique de gestion. La base de production est la seule source de vérité : une correction faite ici est en ligne tout de suite, sans PR ni déploiement. Conception : [gestion conversationnelle](superpowers/specs/2026-12-24-gestion-conversationnelle-design.md).

## Le principe

1. **Simuler.** Sans option, la commande montre avant et après, les pages touchées, les effets et les avertissements. Elle n'écrit rien.
2. **Montrer** le résultat à Quentin, en français simple.
3. **Appliquer.** Opération simple : `--apply`. Opération sensible : `confirmer <code>`, seulement après son oui, avec le code de la simulation et la même commande au complet.

Le code ne vaut que pour cette opération, ces valeurs et l'état lu. Si la fiche a changé, il faut refaire la simulation. Il ne prouve pas que Quentin a dit oui : ne jamais le recopier sans ce oui.

Sans `--env prod`, tout se passe dans la base locale. En production, une commande d'écriture refuse de partir d'un dossier en retard sur `main`.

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
| `historique` | `--cafe`, `--limite` | lecture |

Une fiche tenue par son gérant rend toute modification sensible. Le gérant doit être prévenu.

Les autres gestes passent encore par `scripts/ops/` et y restent possibles en secours.

## Annuler

```bash
npx tsx scripts/wc.ts historique --cafe <slug> --env prod
```

`annuler` remet l'état d'avant pour les seules données touchées. Si la fiche a changé depuis, il refuse et montre les deux versions. L'annulation est elle-même annulable.

- Une ligne plus ancienne que le moteur ne garde pas l'état d'avant : elle ne s'annule pas ici.
- Une contribution validée s'annule depuis la page Gestion ou avec `scripts/ops/contributions.ts undo`. Sa photo quitte la fiche tout de suite et peut revenir pendant 90 jours.
- La date de première publication d'un café ne revient jamais en arrière.

## Ce que l'historique ne contient jamais

Le mot libre d'un membre, le nom de son crédit photo, son e-mail. Ils restent dans sa proposition, qui part avec son compte.

## Ajouter une opération

L'écrire dans `src/domain/ops/`, l'ajouter à `OPERATIONS` et à ce tableau. Elle rend des lignes « avant / après » ; le moteur s'occupe du contrôle, de l'écriture, de l'historique et de l'annulation. `tests/unit/ops-docs.test.ts` refuse une opération absente d'ici.
