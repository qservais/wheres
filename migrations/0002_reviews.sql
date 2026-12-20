CREATE TABLE `review_replies` (
	`review_id` text PRIMARY KEY NOT NULL,
	`cafe_id` text NOT NULL,
	`manager_user_id` text NOT NULL,
	`body` text NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`review_id`) REFERENCES `reviews`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`manager_user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "review_replies_body" CHECK(length(body) <= 500)
);
--> statement-breakpoint
CREATE TABLE `review_reports` (
	`review_id` text NOT NULL,
	`reporter` text NOT NULL,
	`reason` text,
	`created_at` integer NOT NULL,
	PRIMARY KEY(`review_id`, `reporter`),
	FOREIGN KEY (`review_id`) REFERENCES `reviews`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `reviews` (
	`id` text PRIMARY KEY NOT NULL,
	`cafe_id` text NOT NULL,
	`user_id` text NOT NULL,
	`body` text NOT NULL,
	`tags` text DEFAULT '[]' NOT NULL,
	`status` text DEFAULT 'published' NOT NULL,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "reviews_status" CHECK(status IN ('published', 'hidden', 'removed')),
	CONSTRAINT "reviews_body" CHECK(length(body) <= 280)
);
--> statement-breakpoint
CREATE UNIQUE INDEX `reviews_user_cafe` ON `reviews` (`user_id`,`cafe_id`);--> statement-breakpoint
CREATE INDEX `reviews_cafe_status` ON `reviews` (`cafe_id`,`status`,`created_at`);