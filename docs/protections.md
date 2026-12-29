# Protections et récupération

Validées par Quentin le 24/12/2026. Aucune ne dépend de son Mac.

## `main`

Règle GitHub « main protégée », valable pour tout le monde, sans exception :

- passage obligatoire par une PR, sans approbation d'une deuxième personne ;
- contrôle « Validation » au vert. Il lance les tests du site, sauf si la PR ne touche que `mobile/` ou des fichiers `.md` ;
- ni force push, ni suppression de la branche.

Fusionner ne met rien en ligne : le site se déploie à part.

## TestFlight par GitHub (secours)

L'envoi habituel part du Mac. Celui de GitHub passe par l'espace protégé `testflight` : lancement à la main depuis `main` avec les cases « ios » et « testflight », et après l'accord de Quentin (**Actions**, le lancement, **Review deployments**). Il peut approuver un envoi qu'il a lancé lui-même. Un envoi non approuvé ne part pas ; GitHub l'abandonne au bout de 30 jours.

Les clés sont à mettre dans l'espace protégé : `mobile/README.md`. Tant que les anciens secrets du dépôt existent, un workflow modifié sur une autre branche peut encore les lire.

## Récupération, depuis n'importe quel navigateur

- **Règle bloquante** : `github.com/qservais/wheres`, **Settings**, **Rules**, **Rulesets**, « main protégée », **Disabled**. La remettre sur **Active** ensuite.
- **Mauvaise fusion** : bouton **Revert** de la PR, qui ouvre une PR inverse.
- **Mauvais déploiement** : tableau de bord Cloudflare, le Worker du site, **Deployments**, revenir à la version précédente. Le code revient, pas la base.
- **Base abîmée** : Cloudflare D1, Time Travel. À faire avec Claude, jamais seul depuis un téléphone.
- **Mac perdu** : tout est sur GitHub et Cloudflare. Il faut l'accès à ces deux comptes, donc leurs codes de récupération gardés hors du Mac.
