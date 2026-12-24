ALTER TABLE `audit_log` ADD `op_key` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `channel` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `before` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `after` text;--> statement-breakpoint
ALTER TABLE `audit_log` ADD `undoes` text;--> statement-breakpoint
CREATE UNIQUE INDEX `audit_log_op_key` ON `audit_log` (`op_key`);--> statement-breakpoint
CREATE UNIQUE INDEX `audit_log_undoes` ON `audit_log` (`undoes`);--> statement-breakpoint
-- Les textes de membres et de gérants copiés autrefois dans l'historique. Les deux requêtes sont à rejouer après le déploiement : l'ancien code peut encore en écrire entre-temps.
UPDATE `audit_log` SET `payload` = json_remove(`payload`, '$.asked.text', '$.asked.credit', '$.published.text', '$.published.credit') WHERE `action` = 'contribution.accepted';--> statement-breakpoint
-- L'état d'une date particulière contient la note du gérant. Sans la proposition, on ne sait plus de quoi il s'agit : on retire aussi.
UPDATE `audit_log` SET `payload` = json_remove(`payload`, '$.before', '$.now', '$.after') WHERE `action` IN ('contribution.review', 'contribution.accepted', 'contribution.cancelled') AND NOT EXISTS (SELECT 1 FROM `contributions` WHERE `contributions`.`id` = `audit_log`.`entity_id` AND `contributions`.`kind` <> 'exception');
