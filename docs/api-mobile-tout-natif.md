# Tout natif : écran par écran, ce que le site fournit

Décision du 28/12/2026 : plus aucune page du site dans le cadre de l'app iPhone. Ce tableau dit, pour chaque écran encore web, ce qui existait et suffit, et ce qu'il a fallu ajouter. Tout est prêt côté site. Le détail de chaque route est dans `docs/api-mobile.md`.

| Écran | Existait et suffit | Ajouté |
|---|---|---|
| Connexion | Routes de Better Auth sous `/api/auth/` : Apple et Google par jeton, code et lien par e-mail | rien |
| Réglages, pseudo | `GET /api/me/settings/`, `POST /api/profile/` | `POST /api/me/settings/`, un champ à la fois |
| Se déconnecter | `POST /api/auth/sign-out` | rien |
| Supprimer mon compte | `POST /api/account/delete/` | sa réponse JSON, et 503 en panne de session |
| Corriger un passage | boisson, note, photo, suppression | la réponse JSON de `POST /api/visits/{id}/date/` |
| Remplir mon passeport | `POST /api/visits/past/`, `GET /api/cafes.json?city=`, `cafes` du journal | les stickers gagnés, nommés et dessinés |
| Mon document | | `GET /api/me/document/` |
| Passeport d'une autre ville | `cities` de `GET /api/me/passport/`, `?ville=` du journal | rien |
| Page d'un membre, d'un ami, lien d'invitation | `POST /api/friends/`, `shareUrl` de `GET /api/me/friends/` | `GET /api/members/{pseudo}/` |
| Classement | | `GET /api/leaderboard/` |
| Avis | écrire, supprimer, signaler, bloquer, répondre | `form` et `labels` dans `GET /api/reviews/`, refus en JSON |
| Proposer un café, une correction | `POST /api/contributions/`, `POST /api/contributions/question/` | `GET /api/contributions/form/`, la réponse JSON du retrait |
| Revendiquer une fiche | | `GET /api/claims/`, la réponse JSON de l'envoi |
| Espace gérant | `POST /api/shop/validate/` | `GET /api/owner/`, `GET /api/owner/{cafe}/`, la réponse JSON des envois |
| Gestion | `GET /api/gestion/photo/{id}/` | `GET /api/gestion/contributions/`, son détail, `GET /api/gestion/historique/`, la réponse JSON des décisions |
| Méthode, horaires, confidentialité, conditions, mentions légales | | `GET /api/pages/{page}.json`, tiré des pages elles-mêmes |
| Ville, tours de quartier, sélections | `GET /api/cafes.json` | `GET /api/cities/{ville}.json` |
| Cafés ouverts aujourd'hui | horaires de `GET /api/cafes.json` | rien |
| Se désinscrire du récap | `emailRecap` des réglages | rien |
| Passeport et accueil d'un invité | `GET /api/stickers.json`, `GET /api/cafes.json` | rien |

## Ce qui reste hors de l'app

- Le lien de désinscription d'un e-mail porte un jeton signé et marche sans connexion. Ouvert dans l'app, il mène aux réglages si une session est ouverte ; sinon, au navigateur.
- Les stickers Mystère encore verrouillés : le site montre leurs dessins en SVG (`/api/scc/{id}.svg`), l'app ne reçoit que ceux du membre. Rien n'est ajouté.
- Effacer une note ou retirer seulement la photo d'un passage : le site ne le permet pas non plus.
