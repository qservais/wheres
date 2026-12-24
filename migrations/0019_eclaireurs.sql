CREATE TABLE `contribution_prompts` (
	`visit_id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`cafe_id` text NOT NULL,
	`field` text NOT NULL,
	`answer` text,
	`asked_at` integer NOT NULL,
	FOREIGN KEY (`visit_id`) REFERENCES `visits`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE INDEX `contribution_prompts_user` ON `contribution_prompts` (`user_id`,`asked_at`);--> statement-breakpoint
CREATE TABLE `contributions` (
	`id` text PRIMARY KEY NOT NULL,
	`client_key` text NOT NULL,
	`user_id` text,
	`cafe_id` text,
	`kind` text NOT NULL,
	`payload` text NOT NULL,
	`before` text,
	`after` text,
	`photo_key` text,
	`status` text DEFAULT 'pending' NOT NULL,
	`member_reason` text,
	`duplicate_of` text,
	`source` text,
	`media_id` text,
	`decided_by` text,
	`created_at` integer NOT NULL,
	`decided_at` integer,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE set null,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE set null,
	CONSTRAINT "contributions_kind" CHECK(kind IN ('hours', 'exception', 'closure', 'address', 'attribute', 'photo', 'other', 'new_place')),
	CONSTRAINT "contributions_status" CHECK(status IN ('pending', 'review', 'accepted', 'refused', 'duplicate', 'withdrawn', 'cancelled'))
);
--> statement-breakpoint
CREATE UNIQUE INDEX `contributions_client_key` ON `contributions` (`user_id`,`client_key`);--> statement-breakpoint
CREATE INDEX `contributions_user` ON `contributions` (`user_id`,`created_at`);--> statement-breakpoint
CREATE INDEX `contributions_cafe` ON `contributions` (`cafe_id`,`status`);--> statement-breakpoint
CREATE INDEX `contributions_status` ON `contributions` (`status`,`created_at`);--> statement-breakpoint
ALTER TABLE `user` ADD `hide_questions` integer DEFAULT false NOT NULL;