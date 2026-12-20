CREATE TABLE `account` (
	`id` text PRIMARY KEY NOT NULL,
	`account_id` text NOT NULL,
	`provider_id` text NOT NULL,
	`user_id` text NOT NULL,
	`access_token` text,
	`refresh_token` text,
	`id_token` text,
	`access_token_expires_at` integer,
	`refresh_token_expires_at` integer,
	`scope` text,
	`password` text,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE INDEX `account_user` ON `account` (`user_id`);--> statement-breakpoint
CREATE TABLE `api_usage` (
	`day` text NOT NULL,
	`api` text NOT NULL,
	`count` integer DEFAULT 0 NOT NULL,
	PRIMARY KEY(`day`, `api`)
);
--> statement-breakpoint
CREATE TABLE `audit_log` (
	`id` text PRIMARY KEY NOT NULL,
	`actor_id` text,
	`action` text NOT NULL,
	`entity` text NOT NULL,
	`entity_id` text,
	`payload` text,
	`created_at` integer NOT NULL
);
--> statement-breakpoint
CREATE INDEX `audit_log_entity` ON `audit_log` (`entity`,`entity_id`);--> statement-breakpoint
CREATE TABLE `business_claims` (
	`id` text PRIMARY KEY NOT NULL,
	`cafe_id` text NOT NULL,
	`user_id` text NOT NULL,
	`role` text NOT NULL,
	`pro_email` text NOT NULL,
	`proof_type` text NOT NULL,
	`proof_ref` text,
	`challenge_token` text,
	`status` text DEFAULT 'pending' NOT NULL,
	`reviewer_id` text,
	`reason` text,
	`created_at` integer NOT NULL,
	`decided_at` integer,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "business_claims_proof_type" CHECK(proof_type IN ('domain_challenge', 'phone_callback', 'document')),
	CONSTRAINT "business_claims_status" CHECK(status IN ('pending', 'verified', 'refused', 'disputed', 'revoked'))
);
--> statement-breakpoint
CREATE INDEX `business_claims_cafe` ON `business_claims` (`cafe_id`,`status`);--> statement-breakpoint
CREATE INDEX `business_claims_user` ON `business_claims` (`user_id`,`status`);--> statement-breakpoint
CREATE TABLE `business_managers` (
	`cafe_id` text NOT NULL,
	`user_id` text NOT NULL,
	`granted_at` integer NOT NULL,
	`revoked_at` integer,
	PRIMARY KEY(`cafe_id`, `user_id`),
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `cafe_media` (
	`id` text PRIMARY KEY NOT NULL,
	`cafe_id` text NOT NULL,
	`r2_key` text NOT NULL,
	`source_url` text NOT NULL,
	`author` text NOT NULL,
	`platform` text NOT NULL,
	`retrieved_at` integer NOT NULL,
	`alt_fr` text,
	`status` text DEFAULT 'active' NOT NULL,
	`position` integer DEFAULT 0 NOT NULL,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "cafe_media_status" CHECK(status IN ('active', 'removed'))
);
--> statement-breakpoint
CREATE INDEX `cafe_media_cafe` ON `cafe_media` (`cafe_id`,`status`,`position`);--> statement-breakpoint
CREATE TABLE `cafes` (
	`id` text PRIMARY KEY NOT NULL,
	`city_id` text NOT NULL,
	`slug` text NOT NULL,
	`name` text NOT NULL,
	`address` text NOT NULL,
	`postal_code` text,
	`lat` real NOT NULL,
	`lon` real NOT NULL,
	`coords_source` text,
	`website` text,
	`instagram` text,
	`facebook` text,
	`phone` text,
	`specialties` text DEFAULT '[]' NOT NULL,
	`tags` text DEFAULT '[]' NOT NULL,
	`price_note` text,
	`editorial_fr` text,
	`editorial_author` text,
	`status` text DEFAULT 'draft' NOT NULL,
	`verified_at` integer,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`city_id`) REFERENCES `cities`(`id`) ON UPDATE no action ON DELETE no action,
	CONSTRAINT "cafes_status" CHECK(status IN ('draft', 'to_verify', 'published', 'temp_closed', 'closed'))
);
--> statement-breakpoint
CREATE UNIQUE INDEX `cafes_city_slug` ON `cafes` (`city_id`,`slug`);--> statement-breakpoint
CREATE INDEX `cafes_city_status` ON `cafes` (`city_id`,`status`);--> statement-breakpoint
CREATE TABLE `cities` (
	`id` text PRIMARY KEY NOT NULL,
	`country_id` text NOT NULL,
	`slug` text NOT NULL,
	`name_fr` text NOT NULL,
	`lat` real NOT NULL,
	`lon` real NOT NULL,
	`status` text DEFAULT 'draft' NOT NULL,
	`intro_fr` text,
	`method_fr` text,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`country_id`) REFERENCES `countries`(`id`) ON UPDATE no action ON DELETE no action,
	CONSTRAINT "cities_status" CHECK(status IN ('draft', 'published'))
);
--> statement-breakpoint
CREATE UNIQUE INDEX `cities_country_slug` ON `cities` (`country_id`,`slug`);--> statement-breakpoint
CREATE TABLE `collection_items` (
	`collection_id` text NOT NULL,
	`version` integer NOT NULL,
	`cafe_id` text NOT NULL,
	PRIMARY KEY(`collection_id`, `version`, `cafe_id`),
	FOREIGN KEY (`collection_id`) REFERENCES `collections`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE no action
);
--> statement-breakpoint
CREATE TABLE `collections` (
	`id` text PRIMARY KEY NOT NULL,
	`slug` text NOT NULL,
	`kind` text NOT NULL,
	`city_id` text,
	`version` integer DEFAULT 1 NOT NULL,
	`title_fr` text NOT NULL,
	FOREIGN KEY (`city_id`) REFERENCES `cities`(`id`) ON UPDATE no action ON DELETE no action,
	CONSTRAINT "collections_kind" CHECK(kind IN ('city_reference', 'editorial'))
);
--> statement-breakpoint
CREATE UNIQUE INDEX `collections_slug_unique` ON `collections` (`slug`);--> statement-breakpoint
CREATE TABLE `countries` (
	`id` text PRIMARY KEY NOT NULL,
	`slug` text NOT NULL,
	`name_fr` text NOT NULL,
	`currency` text NOT NULL,
	`status` text DEFAULT 'draft' NOT NULL,
	CONSTRAINT "countries_status" CHECK(status IN ('draft', 'published'))
);
--> statement-breakpoint
CREATE UNIQUE INDEX `countries_slug_unique` ON `countries` (`slug`);--> statement-breakpoint
CREATE TABLE `edit_requests` (
	`id` text PRIMARY KEY NOT NULL,
	`cafe_id` text NOT NULL,
	`user_id` text,
	`field` text NOT NULL,
	`old_value` text,
	`new_value` text,
	`sensitive` integer NOT NULL,
	`status` text DEFAULT 'pending' NOT NULL,
	`created_at` integer NOT NULL,
	`decided_by` text,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE set null,
	CONSTRAINT "edit_requests_status" CHECK(status IN ('pending', 'approved', 'refused'))
);
--> statement-breakpoint
CREATE INDEX `edit_requests_status` ON `edit_requests` (`status`,`cafe_id`);--> statement-breakpoint
CREATE TABLE `favorites` (
	`user_id` text NOT NULL,
	`cafe_id` text NOT NULL,
	`created_at` integer NOT NULL,
	PRIMARY KEY(`user_id`, `cafe_id`),
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `field_sources` (
	`cafe_id` text NOT NULL,
	`field` text NOT NULL,
	`source_url` text NOT NULL,
	`source_type` text NOT NULL,
	`verified_at` integer NOT NULL,
	PRIMARY KEY(`cafe_id`, `field`, `source_url`),
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `opening_exceptions` (
	`id` text PRIMARY KEY NOT NULL,
	`cafe_id` text NOT NULL,
	`date` text NOT NULL,
	`closed` integer NOT NULL,
	`opens` text,
	`closes` text,
	`note` text,
	`source` text NOT NULL,
	`created_by` text,
	`status` text DEFAULT 'pending' NOT NULL,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "opening_exceptions_status" CHECK(status IN ('pending', 'approved'))
);
--> statement-breakpoint
CREATE INDEX `opening_exceptions_cafe_date` ON `opening_exceptions` (`cafe_id`,`date`);--> statement-breakpoint
CREATE TABLE `opening_hours` (
	`cafe_id` text NOT NULL,
	`weekday` integer NOT NULL,
	`opens` text NOT NULL,
	`closes` text NOT NULL,
	`source` text NOT NULL,
	`verified_at` integer NOT NULL,
	PRIMARY KEY(`cafe_id`, `weekday`, `opens`),
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "opening_hours_weekday" CHECK(weekday BETWEEN 0 AND 6)
);
--> statement-breakpoint
CREATE TABLE `place_links` (
	`cafe_id` text PRIMARY KEY NOT NULL,
	`provider` text DEFAULT 'google' NOT NULL,
	`place_id` text NOT NULL,
	`match_status` text DEFAULT 'proposed' NOT NULL,
	`matched_at` integer NOT NULL,
	`checked_at` integer,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "place_links_provider" CHECK(provider = 'google'),
	CONSTRAINT "place_links_match_status" CHECK(match_status IN ('proposed', 'confirmed', 'stale'))
);
--> statement-breakpoint
CREATE TABLE `session` (
	`id` text PRIMARY KEY NOT NULL,
	`expires_at` integer NOT NULL,
	`token` text NOT NULL,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	`ip_address` text,
	`user_agent` text,
	`user_id` text NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE UNIQUE INDEX `session_token_unique` ON `session` (`token`);--> statement-breakpoint
CREATE INDEX `session_user` ON `session` (`user_id`);--> statement-breakpoint
CREATE TABLE `user` (
	`id` text PRIMARY KEY NOT NULL,
	`name` text NOT NULL,
	`email` text NOT NULL,
	`email_verified` integer DEFAULT false NOT NULL,
	`image` text,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	`role` text DEFAULT 'user' NOT NULL,
	`public_name` text,
	`lang` text DEFAULT 'fr' NOT NULL,
	CONSTRAINT "user_role" CHECK(role IN ('user', 'editor', 'admin'))
);
--> statement-breakpoint
CREATE UNIQUE INDEX `user_email_unique` ON `user` (`email`);--> statement-breakpoint
CREATE TABLE `user_badges` (
	`user_id` text NOT NULL,
	`badge_id` text NOT NULL,
	`rule_version` integer NOT NULL,
	`awarded_at` integer NOT NULL,
	PRIMARY KEY(`user_id`, `badge_id`),
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `verification` (
	`id` text PRIMARY KEY NOT NULL,
	`identifier` text NOT NULL,
	`value` text NOT NULL,
	`expires_at` integer NOT NULL,
	`created_at` integer,
	`updated_at` integer
);
--> statement-breakpoint
CREATE INDEX `verification_identifier` ON `verification` (`identifier`);--> statement-breakpoint
CREATE TABLE `visits` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`cafe_id` text NOT NULL,
	`visited_on` text NOT NULL,
	`confirmation` text DEFAULT 'declared' NOT NULL,
	`note_private` text,
	`photo_r2_key` text,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "visits_confirmation" CHECK(confirmation IN ('declared', 'confirmed'))
);
--> statement-breakpoint
CREATE INDEX `visits_user` ON `visits` (`user_id`,`visited_on`);