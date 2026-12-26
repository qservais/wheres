# Recette du parcours mobile : ouvrir une adresse, tamponner, revenir

Relevé le 26/12/2026 (issue 149). Le parcours : Explorer filtré, fiche, grain replié puis déplié, tampon central, position refusée, téléphone verrouillé puis repris, réseau lent ou coupé.

Aucun passage n'a été enregistré en production : l'API des visites est simulée dans le navigateur de test, sur la base locale fabriquée par `scripts/e2e-prepare.ts`.

## Grille par support

« Passé » : un test automatique le prouve. « Non testé » : personne ne l'a vérifié, ce n'est pas un succès.

| Contrôle | Chromium mobile | WebKit (moteur de Safari) | Mode app (coque) | Vrai iPhone | VoiceOver |
|---|---|---|---|---|---|
| 320 et 390 px : rien ne déborde, cibles de 44 px, feuilles entières | passé | passé | débordement des pages seulement, à 390 px | non testé | sans objet |
| Texte agrandi à 135 % (320, 375 et 390 px) | passé | passé | débordement des pages seulement, à 375 px | non testé | sans objet |
| Mouvement réduit : les feuilles s'ouvrent et se ferment | passé | passé | non testé | non testé | sans objet |
| Clavier : ouvrir « Où es-tu ? », Échap, focus rendu au tampon | passé | fermeture seule (Safari ne donne pas le focus à un bouton touché) | non testé | sans objet | non testé |
| Grain replié : tampon inerte, le déplier n'ouvre rien | passé | passé | non testé | non testé | non testé |
| Position refusée : un message, la recherche et « Noter ma visite » restent | passé | passé pour « Où es-tu ? » | non testé | non testé | non testé |
| Position imprécise : envoyée telle quelle, jamais annoncée comme tampon | passé | non testé (Playwright ne règle pas la position de WebKit) | non testé | non testé | sans objet |
| Double toucher, réseau lent : un seul envoi, un seul ticket | passé | passé | non testé | non testé | sans objet |
| Réseau coupé à l'envoi : pas de faux succès, la note reste, réessayer suffit | passé | passé | non testé | non testé | non testé |
| Serveur en panne ou trop de demandes : message sur la fiche, saisie gardée | passé | passé | non testé | non testé | non testé |
| Verrouillage pendant la lecture de position, puis reprise | passé (simulé) | passé (simulé) | non testé | non testé | sans objet |
| Succès, ticket, « Ranger le ticket » | passé | non testé | passé | non testé | non testé |
| Retour : recherche, résultats et défilement retrouvés | passé | passé | non testé | non testé | sans objet |
| Un seul gain par jour, même à deux envois simultanés | passé côté serveur | sans objet | sans objet | sans objet | sans objet |

Tests : `tests/e2e/parcours-terrain.spec.ts`, `tampon.spec.ts`, `cafe-visit-card.spec.ts`, `onglets.spec.ts`, `app-mode.spec.ts` ; côté serveur `tests/integration/gamification.test.ts` et `check-in-integrity.test.ts`.

## Écarts trouvés et corrigés

1. **Pied de page** : avec un texte agrandi, « Langue : FR » sortait de l'écran et toute la page défilait de côté. La ligne se replie.
2. **Explorer** : sous Safari, à 375 px avec le texte de l'iPhone au plus grand, la barre de recherche et de filtres dépassait de 8 px. Elle tient dans l'écran.
3. **Feuille de visite** : le champ « Photo » dépassait de la feuille en texte agrandi. Il reste dedans.
4. **Serveur en panne ou trop de demandes à l'envoi** : la page quittait la fiche pour une page d'erreur nue et la note saisie était perdue. Un message s'affiche sur place, amené à l'écran s'il était caché : « Ça coince de notre côté : on n'a pas pu confirmer ta visite. Réessaie dans un instant, elle ne sera pas comptée deux fois. » Il ne dit pas que rien n'est enregistré : une panne peut tomber juste après l'écriture.

## Limites connues, laissées telles quelles

- Les « passé » supposent une base de test neuve : si le compte de test a déjà une visite du jour sur la fiche utilisée, les tests de la feuille de visite sont ignorés, pas réussis.
- Sur le web, les libellés de la barre du bas grossissent avec le texte du navigateur et se serrent à 135 %. Dans l'app, ils gardent leur taille (testé).
- Le verrouillage est simulé (page masquée, puis délai de position dépassé). Seul un vrai téléphone dit ce que fait iOS.

## Parcours court sur un vrai iPhone

À faire avec le build déjà chez les testeurs : le site est l'app, aucun envoi TestFlight n'est nécessaire. Dix minutes, près d'un café du guide. Ces essais se regroupent avec ceux du widget et des alertes (issue 144).

1. Explorer : chercher une rue, ouvrir une fiche du bas de la liste, revenir. La recherche et la position dans la liste sont là.
2. Sur la fiche, faire défiler : la barre se replie en grain. Toucher le grain : elle se déplie, rien d'autre ne s'ouvre.
3. Tampon central, « Autour de moi », refuser la position : le message s'affiche, chercher le café par son nom marche.
4. Choisir le café, « Confirmer sur place », verrouiller le téléphone pendant « On cherche où tu es… », attendre dix secondes, déverrouiller. La feuille est toujours là. Selon le moment du verrouillage : un seul tampon, ou le message « Position refusée ou introuvable ». Jamais deux tampons, jamais un ticket sans passage dans le journal. Si le tampon est passé, les étapes 5 et 6 se font dans un autre café.
5. Mode avion, « Noter ma visite » : « Connexion perdue », la note est gardée. Couper le mode avion, réessayer : un seul ticket.
6. Au comptoir, position permise : « Confirmer sur place », le ticket de tampon se pose, puis « Ranger le ticket ». Le journal montre un seul passage et un seul gain.
7. Réglages de l'iPhone, texte au plus grand : rouvrir la feuille de visite, tout se lit et « Annuler » se touche.
8. VoiceOver : la feuille « Où es-tu ? » s'annonce à l'ouverture, le message de position refusée est lu, le ticket est lu quand il se pose.

Noter pour chaque étape : passé, raté (avec une capture), ou non fait.
