CREATE TABLE `friendships` (
	`id` text PRIMARY KEY NOT NULL,
	`from_id` text NOT NULL,
	`to_handle` text NOT NULL,
	`to_id` text,
	`created_at` integer NOT NULL,
	`accepted_at` integer,
	FOREIGN KEY (`from_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`to_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "friendships_not_self" CHECK(from_id <> to_id)
);
--> statement-breakpoint
CREATE UNIQUE INDEX `friendships_pair` ON `friendships` (`from_id`,`to_id`);--> statement-breakpoint
CREATE INDEX `friendships_to` ON `friendships` (`to_id`);--> statement-breakpoint
ALTER TABLE `user` ADD `friends_hide_visits` integer DEFAULT false NOT NULL;