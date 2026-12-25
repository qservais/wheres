# Les Éclaireurs du café : mode d'emploi

Un membre propose, la rédaction tranche : dans l'espace de gestion, ou par les commandes plus bas, gardées en secours. Même moteur (`src/domain/contribution-review.ts`), mêmes contrôles, même journal.

## L'espace de gestion

Moi → Gestion (`/fr/profil/gestion/`), pour un compte au rôle `admin` seulement. Le rôle est relu en base à chaque page, photo et action ; un autre membre voit une page introuvable. Décider demande une connexion de moins de 24 h.

- Valider, corriger, refuser, regrouper, annuler une validation, reprendre un refus. Un signalement coché « Régler aussi » devient un doublon de la proposition validée, ou est refusé avec la même raison.
- Restent à faire par Claude : créer la fiche d'un nouveau café, replacer un café qui déménage, rouvrir un café après une fermeture temporaire, fabriquer les tailles d'une photo publiée (`media-variants.ts`).
- Donner ou retirer l'accès : `npx tsx scripts/ops/set-role.ts --env prod --email <email> --role admin` (ou `user`), puis la ligne `confirmer` qu'il donne.
- Ajouter un module : une ligne dans `src/domain/gestion.ts`, ses pages sous `src/pages/[lang]/profil/gestion/<module>/`, ses actions sous `src/pages/api/gestion/`. Chacune appelle `requireAdmin` : `tests/unit/gestion.test.ts` échoue sinon.

## Les commandes

Rien n'est publié sans le oui de Quentin. Chaque décision montre d'abord ce qu'elle ferait, n'écrit rien, et donne la ligne `confirmer` à lancer après ce oui (`docs/gestion.md`).

Toutes les simulations commencent par `npx tsx scripts/ops/contributions.ts` et finissent par `--env prod` (sans cela, elles lisent la base locale).

## E-mails à la rédaction

Envoyés à contact@wheres.coffee (`src/domain/contribution-mails.ts`). Jamais de photo, de mot libre ni de nom de membre dedans. Chaque proposition a son lien vers l'espace de gestion.

- Fermeture signalée : tout de suite.
- Chaque matin, 7 h l'hiver et 8 h l'été : la file en attente, seulement si une proposition est arrivée ou vient de passer 72 h.

## Tous les jours

```bash
npx tsx scripts/ops/contributions.ts list --env prod
npx tsx scripts/ops/contributions.ts show <id> --env prod
npx tsx scripts/ops/contributions.ts export --env prod
```

- `list` : la file ouverte, la plus ancienne d'abord. `semblables` et `contradictoires` donnent les autres propositions sur le même sujet. `aRouvrir` rappelle les fermetures temporaires dont la date est passée. Filtres : `--status`, `--type`, `--cafe <slug>`.
- `show` : valeur à l'envoi, valeur actuelle, valeur proposée, et la photo privée copiée dans `.wrangler/contributions/` (ignoré par git ; à effacer après la décision).
- `export` : la même chose pour toute la file, dans une page à ouvrir sur le Mac.

## Décider

```bash
npx tsx scripts/ops/contributions.ts accept <id> --source "https://…" --env prod
npx tsx scripts/wc.ts confirmer <code> contributions accept <id> --source "https://…" --env prod
npx tsx scripts/ops/contributions.ts refuse <id> --raison "Le café nous a confirmé l'ancien horaire." --env prod
npx tsx scripts/ops/contributions.ts duplicate <id> --de <id gardé> --env prod
npx tsx scripts/ops/contributions.ts review <id> --env prod
npx tsx scripts/ops/contributions.ts undo <id> --env prod
```

- `--source` est obligatoire : une adresse web, ou quelques mots (« appelé le 3 janvier »).
- `--raison` est lue par le membre. `--note` reste dans le journal.
- `review` affiche « À vérifier » au membre et repart de la valeur actuelle. À lancer quand `accept` dit que la fiche a changé.
- `undo` demande `--gerant-prevenu` si la fiche est tenue par un gérant. Il remet l'ancienne valeur, sauf si quelqu'un a modifié la fiche depuis. Les stickers acquis restent ; ceux qui ne tiennent plus sont listés dans `stickersARevoir`.

## Corriger avant d'accepter

`--valeur` reçoit un JSON. Seuls les champs donnés changent, sauf `days` qui remplace la liste des jours (0 = lundi).

```bash
accept <id> --source "…" --valeur '{"days":{"1":[{"opens":"08:00","closes":"12:00"},{"opens":"13:30","closes":"18:00"}]}}'
accept <id> --source "…" --valeur '{"value":"no"}'
accept <id> --source "…" --valeur '{"address":"Rue Neuve 4","postalCode":"4000"}' --lat 50.64 --lon 5.57
```

Cas particuliers :

- **Fiche tenue par son gérant** : `accept` s'arrête. Vois avec le gérant, puis ajoute `--gerant-prevenu`.
- **Nouveau café** : crée et publie d'abord la fiche comme d'habitude, puis `accept <id> --cafe <slug> --source "…"`.
- **Déménagement** : `--lat` et `--lon` sont obligatoires. Une autre adresse du même nom est un autre café : crée une fiche.
- **Fermeture définitive** : preuve officielle, ou deux sources. Le nombre de signalements n'en est pas une. Les bons ne bougent pas.
- **Photo pour la galerie** : regarde-la avant. Après `accept`, lance `scripts/ops/media-variants.ts` pour ses tailles.
- **Autre précision** : `accept` n'écrit rien sur la fiche. Fais la correction d'abord.

## Le reste

- `answers` : réponses aux questions des tickets, comptées par café. Un signal, jamais une preuve.
- `reconcile` : rejoue l'attribution des stickers (après une coupure). Rejouable sans risque.
- La base de production est la seule référence : ne mets pas `data/liege` à jour, ces fichiers ne servent plus qu'aux tests.
- Les photos partent 90 jours après la décision. Elles passent par Cloudflare Images (`IMAGES`) : si le service refuse, la proposition part sans être perdue et le membre lit « réessaie ». Aucune photo n'est gardée non nettoyée.
- Couper la fonction : `ECLAIREURS = false` dans `src/lib/features.ts`, puis déployer. Les données et les stickers acquis restent.
