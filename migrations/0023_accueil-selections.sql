CREATE TABLE `selections` (
	`id` text PRIMARY KEY NOT NULL,
	`city_id` text NOT NULL,
	`theme` text,
	`title` text NOT NULL,
	`intro` text,
	`pinned` text DEFAULT '[]' NOT NULL,
	`excluded` text DEFAULT '[]' NOT NULL,
	`featured` integer DEFAULT false NOT NULL,
	`status` text DEFAULT 'draft' NOT NULL,
	`starts_at` integer,
	`ends_at` integer,
	`created_by` text,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`city_id`) REFERENCES `cities`(`id`) ON UPDATE no action ON DELETE no action,
	CONSTRAINT "selections_status" CHECK(status IN ('draft', 'published', 'withdrawn')),
	CONSTRAINT "selections_dates" CHECK(ends_at IS NULL OR (starts_at IS NOT NULL AND ends_at > starts_at))
);
--> statement-breakpoint
CREATE INDEX `selections_city` ON `selections` (`city_id`,`status`,`starts_at`);--> statement-breakpoint
ALTER TABLE `cities` ADD `timezone` text DEFAULT 'Europe/Brussels' NOT NULL;