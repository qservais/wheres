# Tout natif : écran par écran, ce que le site fournit

Décision du 28/12/2026 : plus aucune page du site dans le cadre de l'app iPhone. Ce tableau dit, pour chaque écran encore web, ce qui existait et suffit, et ce qu'il a fallu ajouter. Tout est prêt côté site. Le détail de chaque route est dans `docs/api-mobile.md`.

| Écran | Existait et suffit | Ajouté |
|---|---|---|
| Connexion | Routes de Better Auth sous `/api/auth/` : Apple et Google par jeton, code et lien par e-mail | rien |
| Réglages, pseudo | `GET /api/me/settings/`, `POST /api/profile/` | `POST /api/me/settings/`, un champ à la fois |
| Se déconnecter | `POST /api/auth/sign-out` | rien |
| Supprimer mon compte | `POST /api/account/delete/` | sa réponse JSON, 503 en panne de session, et `who` : 409 si le compte connecté n'est plus celui qui a confirmé |
| Corriger un passage | boisson, note, photo, suppression | la réponse JSON de `POST /api/visits/{id}/date/` |
| Remplir mon passeport | `POST /api/visits/past/`, `GET /api/cafes.json?city=`, `cafes` du journal | les stickers gagnés, nommés et dessinés, et `cle` : un renvoi ne compte jamais deux fois |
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
| Se désinscrire du récap | `emailRecap` des réglages ; lien d'un e-mail, sans connexion : `POST /fr/desabonnement/?t={jeton}`, 200 si c'est coupé, 400 si le lien est abîmé. Demander avant d'envoyer, jamais à l'ouverture | rien |
| Passeport et accueil d'un invité | écrans fixes, cafés de `GET /api/cafes.json` | rien |

## Trois protections à l'envoi

**Toute écriture sous `/api/`**, en-tête `x-wc-who`, facultatif : les 8 premiers caractères de l'identifiant du membre pour qui l'app écrit, comme la balise `wc-me`, retenus au moment du geste.

- Un autre compte est connecté, ou plus personne : 409 `{ "error": "autre_compte" }`. La route n'est pas atteinte, rien n'est écrit.
- Session illisible : 503 `{ "error": "indisponible" }`. Ce n'est ni une déconnexion, ni un autre compte.
- Sans l'en-tête, rien ne change. `/api/auth/` et les lectures l'ignorent.
- Le contrôle est unique, dans `src/middleware.ts` : une nouvelle route en profite sans rien faire.

**Supprimer mon compte**, corps JSON `{ "who": "…" }`, facultatif : les 8 premiers caractères de l'identifiant du membre, comme la balise `wc-me`. Si c'est un autre compte qui est connecté : 409 `{ "error": "autre_compte" }`, rien n'est supprimé. Sans `who`, rien ne change. Un `who` envoyé dans un formulaire est ignoré.

**Souvenirs**, corps JSON `{ "cle": "…", "items": […] }`. `cle` est facultative, de 8 à 64 caractères parmi `A-Z a-z 0-9 _ -`, sinon 422.

- Une clé par envoi, tirée quand le membre valide. La garder pour renvoyer après une réponse perdue, en tirer une autre dès que la liste ou une date change.
- Le renvoi répond 200 avec `added: 0` : tout est déjà au passeport. Il n'ajoute rien, même un autre jour, même si le passage a été redaté entre-temps. Un café absent du premier envoi, lui, est ajouté.
- Sans `cle`, seul un renvoi le même jour est écarté : un souvenir sans date renvoyé le lendemain compterait deux fois.
- Un souvenir supprimé puis renvoyé avec la même clé revient.

## Limites connues

- Les stickers Mystère encore verrouillés : le site montre leurs dessins en SVG (`/api/scc/{id}.svg`), l'app ne reçoit que ceux du membre. Rien n'est ajouté.
- Effacer une note ou retirer seulement la photo d'un passage : le site ne le permet pas non plus.
