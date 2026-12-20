CREATE TABLE `cafe_likes` (
	`cafe_id` text NOT NULL,
	`voter` text NOT NULL,
	`created_at` integer NOT NULL,
	PRIMARY KEY(`cafe_id`, `voter`),
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `offers` (
	`id` text PRIMARY KEY NOT NULL,
	`cafe_id` text NOT NULL,
	`title` text NOT NULL,
	`description` text,
	`cost` integer NOT NULL,
	`stock` integer NOT NULL,
	`starts_at` integer,
	`ends_at` integer,
	`status` text DEFAULT 'active' NOT NULL,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "offers_status" CHECK(status IN ('draft', 'active', 'archived')),
	CONSTRAINT "offers_cost" CHECK(cost > 0),
	CONSTRAINT "offers_stock" CHECK(stock >= 0)
);
--> statement-breakpoint
CREATE INDEX `offers_status` ON `offers` (`status`);--> statement-breakpoint
CREATE TABLE `redemptions` (
	`id` text PRIMARY KEY NOT NULL,
	`offer_id` text NOT NULL,
	`user_id` text NOT NULL,
	`code` text NOT NULL,
	`created_at` integer NOT NULL,
	`used_at` integer,
	FOREIGN KEY (`offer_id`) REFERENCES `offers`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE UNIQUE INDEX `redemptions_code_unique` ON `redemptions` (`code`);--> statement-breakpoint
CREATE INDEX `redemptions_user` ON `redemptions` (`user_id`);--> statement-breakpoint
CREATE TABLE `woffee_ledger` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`amount` integer NOT NULL,
	`reason` text NOT NULL,
	`ref` text NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE UNIQUE INDEX `woffee_ledger_user_reason_ref` ON `woffee_ledger` (`user_id`,`reason`,`ref`);--> statement-breakpoint
ALTER TABLE `user` ADD `handle` text;--> statement-breakpoint
ALTER TABLE `user` ADD `profile_public` integer DEFAULT false NOT NULL;--> statement-breakpoint
CREATE UNIQUE INDEX `user_handle_unique` ON `user` (`handle`);--> statement-breakpoint
-- Ajout manuel (hors drizzle-kit) : fusion des doublons (membre, café, jour) avant l'index unique.
-- On garde la ligne la plus ancienne, confirmée si l'une l'était, notes réunies, première photo conservée.
UPDATE `visits` SET
	`confirmation` = CASE WHEN EXISTS (SELECT 1 FROM `visits` d WHERE d.user_id = visits.user_id AND d.cafe_id = visits.cafe_id AND d.visited_on = visits.visited_on AND d.confirmation = 'confirmed') THEN 'confirmed' ELSE `confirmation` END,
	`note_private` = (SELECT group_concat(d.note_private, char(10)) FROM `visits` d WHERE d.user_id = visits.user_id AND d.cafe_id = visits.cafe_id AND d.visited_on = visits.visited_on AND d.note_private IS NOT NULL),
	`photo_r2_key` = COALESCE(`photo_r2_key`, (SELECT d.photo_r2_key FROM `visits` d WHERE d.user_id = visits.user_id AND d.cafe_id = visits.cafe_id AND d.visited_on = visits.visited_on AND d.photo_r2_key IS NOT NULL ORDER BY d.rowid LIMIT 1))
WHERE rowid IN (SELECT MIN(rowid) FROM `visits` GROUP BY user_id, cafe_id, visited_on HAVING COUNT(*) > 1);--> statement-breakpoint
DELETE FROM `visits` WHERE rowid NOT IN (SELECT MIN(rowid) FROM `visits` GROUP BY user_id, cafe_id, visited_on);--> statement-breakpoint
CREATE UNIQUE INDEX `visits_user_cafe_day` ON `visits` (`user_id`,`cafe_id`,`visited_on`);