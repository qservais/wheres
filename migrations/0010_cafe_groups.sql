-- Enseignes multi-adresses (Kit V7 §4), affichage seulement : chaque adresse reste un café distinct
-- (visites, scores, stickers, woffees, progression de ville, classement). Additive et rejouable.
-- Rollback : DROP TABLE IF EXISTS `cafe_group_members`; DROP TABLE IF EXISTS `cafe_groups`;
CREATE TABLE IF NOT EXISTS `cafe_groups` (
	`id` text PRIMARY KEY NOT NULL,
	`city_id` text NOT NULL,
	`slug` text NOT NULL,
	`name` text NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`city_id`) REFERENCES `cities`(`id`) ON UPDATE no action ON DELETE no action
);
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS `cafe_groups_city_slug` ON `cafe_groups` (`city_id`,`slug`);--> statement-breakpoint
CREATE TABLE IF NOT EXISTS `cafe_group_members` (
	`cafe_id` text PRIMARY KEY NOT NULL,
	`group_id` text NOT NULL,
	FOREIGN KEY (`cafe_id`) REFERENCES `cafes`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`group_id`) REFERENCES `cafe_groups`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS `cafe_group_members_group` ON `cafe_group_members` (`group_id`);--> statement-breakpoint
-- Les 4 enseignes confirmées par Quentin (Liège). id = city_id:slug ; résolu par slugs, jamais par id de prod.
INSERT OR IGNORE INTO `cafe_groups` (`id`, `city_id`, `slug`, `name`, `created_at`) SELECT `id` || ':balio-cafe', `id`, 'balio-cafe', 'Baliô Café', CAST(unixepoch('subsec') * 1000 AS integer) FROM `cities` WHERE `slug` = 'liege';--> statement-breakpoint
INSERT OR IGNORE INTO `cafe_groups` (`id`, `city_id`, `slug`, `name`, `created_at`) SELECT `id` || ':constantin-cafe', `id`, 'constantin-cafe', 'Constantin Café', CAST(unixepoch('subsec') * 1000 AS integer) FROM `cities` WHERE `slug` = 'liege';--> statement-breakpoint
INSERT OR IGNORE INTO `cafe_groups` (`id`, `city_id`, `slug`, `name`, `created_at`) SELECT `id` || ':get-your-mug', `id`, 'get-your-mug', 'Get Your Mug', CAST(unixepoch('subsec') * 1000 AS integer) FROM `cities` WHERE `slug` = 'liege';--> statement-breakpoint
INSERT OR IGNORE INTO `cafe_groups` (`id`, `city_id`, `slug`, `name`, `created_at`) SELECT `id` || ':les-cafes-meers', `id`, 'les-cafes-meers', 'Les cafés Meers', CAST(unixepoch('subsec') * 1000 AS integer) FROM `cities` WHERE `slug` = 'liege';--> statement-breakpoint
INSERT OR IGNORE INTO `cafe_group_members` (`cafe_id`, `group_id`)
SELECT * FROM (SELECT c.`id`, ci.`id` || ':' || CASE c.`slug`
    WHEN 'balio-cafe' THEN 'balio-cafe' WHEN 'balio-cafe-hors-chateau' THEN 'balio-cafe'
    WHEN 'constantin-cafe-cathedrale' THEN 'constantin-cafe' WHEN 'constantin-cafe-mineurs' THEN 'constantin-cafe'
    WHEN 'get-your-mug-carmes' THEN 'get-your-mug' WHEN 'get-your-mug-guillemins' THEN 'get-your-mug'
    WHEN 'les-cafes-meers' THEN 'les-cafes-meers' WHEN 'les-cafes-meers-adalbert' THEN 'les-cafes-meers' END AS `group_id`
  FROM `cafes` c JOIN `cities` ci ON ci.`id` = c.`city_id` WHERE ci.`slug` = 'liege') WHERE `group_id` IS NOT NULL;
