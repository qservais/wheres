CREATE TABLE `activity_days` (
	`user_id` text NOT NULL,
	`day` text NOT NULL,
	PRIMARY KEY(`user_id`, `day`),
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `favorite_adds` (
	`user_id` text NOT NULL,
	`cafe_id` text NOT NULL,
	`first_added_at` integer NOT NULL,
	PRIMARY KEY(`user_id`, `cafe_id`),
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `secret_stickers` (
	`user_id` text NOT NULL,
	`sticker_id` text NOT NULL,
	`awarded_at` integer NOT NULL,
	`seen_at` integer,
	PRIMARY KEY(`user_id`, `sticker_id`),
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
ALTER TABLE `visits` ADD `confirmed_at` integer;--> statement-breakpoint
-- « À visiter » actuels, avec leur vraie date d'ajout. Les retraits passés sont perdus : rien n'est reconstitué.
INSERT OR IGNORE INTO `favorite_adds` (`user_id`, `cafe_id`, `first_added_at`) SELECT `user_id`, `cafe_id`, `created_at` FROM `favorites`;
