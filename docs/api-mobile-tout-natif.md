# Tout natif : écran par écran, ce que le site fournit

Décision du 28/12/2026 : plus aucune page du site dans le cadre de l'app iPhone. Ce tableau dit, pour chaque écran encore web, ce qui existait et suffit, et ce qu'il a fallu ajouter. Le détail de chaque route est dans `docs/api-mobile.md`.

| Écran | Existe et suffit | Manquait |
|---|---|---|
| Connexion | Routes de Better Auth sous `/api/auth/` : Apple et Google par jeton, code et lien par e-mail | rien |
| Réglages, pseudo | `GET /api/me/settings/`, `POST /api/profile/` | une écriture JSON pour tout le reste |
| Se déconnecter | `POST /api/auth/sign-out` | rien |
| Supprimer mon compte | `POST /api/account/delete/` | une réponse JSON, et 503 en panne de session |
| Corriger un passage | boisson, note, photo, suppression | une réponse JSON pour la date |
| Remplir mon passeport | `POST /api/visits/past/` | la liste des cafés d'une ville et ceux déjà faits |
| Mon document | | la lecture |
| Passeport d'une autre ville | `cities` de `GET /api/me/passport/`, `?ville=` du journal | rien |
| Page d'un membre, d'un ami, lien d'invitation | `POST /api/friends/` | la lecture |
| Classement | | la lecture |
| Avis | écrire, supprimer, signaler, bloquer, répondre | les étiquettes à proposer, le droit d'écrire |
| Proposer un café, une correction | `POST /api/contributions/`, `POST /api/contributions/question/` | les choix du formulaire, un retrait en JSON |
| Revendiquer une fiche | | la lecture, une réponse JSON |
| Espace gérant | `POST /api/shop/validate/` | la liste, la fiche à gérer, une réponse JSON |
| Gestion | `GET /api/gestion/photo/{id}/` | la file, le détail, l'historique, une réponse JSON |
| Méthode, confidentialité, conditions, mentions légales | | la lecture, tirée des pages elles-mêmes |
| Tour de quartier, sélections d'une ville | `GET /api/cafes.json` | les textes et la liste des tours |
