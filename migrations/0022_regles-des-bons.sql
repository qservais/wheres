ALTER TABLE `offers` ADD `validity_days` integer;--> statement-breakpoint
ALTER TABLE `offers` ADD `cooldown_days` integer;--> statement-breakpoint
ALTER TABLE `offers` ADD `once` integer DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE `redemptions` ADD `title` text;--> statement-breakpoint
ALTER TABLE `redemptions` ADD `description` text;--> statement-breakpoint
ALTER TABLE `redemptions` ADD `expires_at` integer;--> statement-breakpoint
ALTER TABLE `redemptions` ADD `again_at` integer;