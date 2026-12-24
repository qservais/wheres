# King du comptoir

Compétition hebdomadaire par adresse. Éteinte tant que `KING_FROM` (src/lib/features.ts) est vide : rien n'est calculé, écrit ni affiché.

- **Noms** : la fonctionnalité s'appelle « King du comptoir », la récompense est une couronne, la rubrique du passeport « Mes couronnes ». La couronne permanente des habitués d'un café (+20 woffees, une fois) s'affiche « Couronne des habitués ». Les identifiants (`crown`, `king-du-comptoir`) ne changent pas.
- **Semaine** : lundi 00 h à lundi suivant 00 h exclu, Europe/Brussels. Moteur : `src/domain/king.ts`.
- **Point** : un par membre, café et jour local avec une visite confirmée sur place (heure du serveur).
- **Victoire** : deux jours au moins ; à égalité, premier à atteindre le total, puis identifiant du membre.
- **Qui joue** : un membre avec pseudo, profil public ou inscrit au classement. Ses dates et heures de passage ne sortent jamais.
- **Clôture** : cron de 3 h 30 UTC, une transaction par semaine (`crown_weeks`, `counter_crowns`, `user_badges`). Relançable ; les nuits ratées se rattrapent.
- **Aucun effet** sur les woffees, les bons, les notifications, le classement ni les stickers secrets.

Activer : `npm run db:migrate:prod` (migration `couronnes`, deux tables ajoutées), mettre un lundi à venir dans `KING_FROM`, déployer.
Éteindre : remettre `''` et déployer. Les couronnes gagnées restent en base et réapparaissent si on rallume.
Essayer en local : `PUBLIC_KING_FROM=<un lundi passé> npm run dev`.
