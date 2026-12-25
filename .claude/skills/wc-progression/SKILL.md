---
name: wc-progression
description: Explique et contrôle la progression de Where's Coffee?. À utiliser quand Quentin demande comment s'obtient un sticker, pourquoi un membre ne l'a pas, d'attribuer un sticker dû, l'état des quartiers d'une ville, la quête de la semaine, ou pourquoi un iPhone n'a pas reçu de notification de proximité. Pour changer le quartier d'un café, utiliser wc-gerer.
---

# Stickers, quartiers, quêtes, notifications

Commandes et règles : `docs/gestion.md`, lu depuis un dossier identique à `main`. Le vrai site demande `--env prod`.

1. **Expliquer un sticker** : `sticker voir --sticker <id>`. Reprendre la règle avec les mots du site. Un sticker secret : dire qu'il est secret, rien de plus, même à Quentin dans un texte qui pourrait être publié.
2. **« Pourquoi ne l'a-t-il pas ? »** : ajouter `--membre`, avec l'identifiant ou l'e-mail que Quentin donne. Répondre par l'avancement. Une visite notée ne compte pas là où il faut un tampon.
3. **Sticker dû** (`aAttribuer`) : `scripts/ops/stickers-manquants.ts`, dire que le membre n'aura pas l'animation d'ouverture, montrer le bilan, attendre son oui, puis `confirmer`. Jamais un sticker dont la règle n'est pas remplie, jamais un retrait.
4. **Ville et quartiers** : `ville voir --ville liege`. Un quartier fait un sticker à partir de deux cafés.
5. **Quête** : `quete voir`, avec `--membre` pour une personne précise.
6. **Notification de proximité** : `notification voir --cafe <slug>` dit si le café est surveillable. S'il l'est, continuer sur l'iPhone, une question à la fois : app récente et rouverte récemment, alerte activée dans Moi, Paramètres ; notifications et position permises ; café dans la liste du diagnostic. Un café déjà visité, déjà signalé depuis moins de 7 jours ou à moins d'un kilomètre d'un café signalé se tait. Ne jamais dire qu'un téléphone a sonné : rien ne le mesure.

Changer une règle, une récompense ou un texte de notification : c'est du code, avec l'accord de Quentin.
