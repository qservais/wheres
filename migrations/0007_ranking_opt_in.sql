ALTER TABLE `user` ADD `ranking_opt_in` integer DEFAULT false NOT NULL;--> statement-breakpoint
-- Les profils publics figuraient déjà au classement (annoncé dans les réglages) : ils y restent. Aucun profil privé n'est exposé.
UPDATE `user` SET `ranking_opt_in` = 1 WHERE `profile_public` = 1;
