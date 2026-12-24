ALTER TABLE `audit_log` ADD `op_key` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `channel` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `before` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `after` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `undoes` text;--> statement-breakpoint
CREATE UNIQUE INDEX `audit_log_op_key` ON `audit_log` (`op_key`);--> statement-breakpoint
CREATE UNIQUE INDEX `audit_log_undoes` ON `audit_log` (`undoes`);--> statement-breakpoint
-- Les textes de membres copiés autrefois dans l'historique. À rejouer après le déploiement : l'ancien code peut encore en écrire entre-temps.
UPDATE `audit_log` SET `payload` = json_remove(`payload`, '$.asked.text', '$.asked.credit', '$.published.text', '$.published.credit') WHERE `action` = 'contribution.accepted';
