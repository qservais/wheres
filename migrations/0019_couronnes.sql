CREATE TABLE `counter_crowns` (
	`cafe_id` text NOT NULL,
	`week` text NOT NULL,
	`user_id` text NOT NULL,
	`points` integer NOT NULL,
	PRIMARY KEY(`cafe_id`, `week`),
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE INDEX `counter_crowns_user` ON `counter_crowns` (`user_id`);--> statement-breakpoint
CREATE TABLE `crown_weeks` (
	`week` text PRIMARY KEY NOT NULL,
	`closed_at` integer NOT NULL
);
