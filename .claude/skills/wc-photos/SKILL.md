---
name: wc-photos
description: Gère les photos des fiches de Where's Coffee?. À utiliser quand Quentin envoie une photo d'un café, ou demande d'en ajouter, changer la couverture, l'ordre, le cadrage ou le crédit, masquer ou supprimer une photo, et pour tout lot de photos validées envoyé par ChatGPT.
---

# Photos d'une fiche

Un lot de ChatGPT (branche `depot/photos/…`, registre des lots) : suivre `docs/photos.md` de bout en bout.

Commandes et règles : `docs/gestion.md`. Toujours avec `--env prod` pour le vrai site, après une simulation.

1. **Regarder chaque photo** avant tout. Personne de reconnaissable sans accord, pas de capture d'écran, bon café. Une photo floue ou petite : le dire.
2. **Droits.** Demander l'origine si Quentin ne l'a pas dite : prise par Quentin, envoyée par le café, ou publiée par le café. Ne jamais la deviner. Le crédit est public : pas de nom de famille sans accord.
3. **Décrire** ce qu'on voit dans `--description`, en une phrase courte, sans tiret cadratin.
4. **Simuler**, puis `--apply`. Une fiche tenue par son gérant demande l'accord de Quentin et `confirmer <code>`.
5. **Cadrer** si le sujet est coupé : ouvrir la fiche en format téléphone, puis `photo cadrer`.
6. **Vérifier en ligne** la fiche et sa vignette, puis rendre compte avec la commande d'annulation en réserve.

`photo effacer` est irréversible : seulement sur une demande claire de Quentin. Sinon, `photo masquer`.
