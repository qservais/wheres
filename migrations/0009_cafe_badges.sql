-- Badges éditoriaux : colonnes nullables, aucun backfill (les cafés importés restent sans « Nouveau ! » ni « Institution »).
ALTER TABLE `cafes` ADD `guide_published_at` integer;--> statement-breakpoint
ALTER TABLE `cafes` ADD `institution_at` integer;--> statement-breakpoint
ALTER TABLE `cafes` ADD `institution_reason` text;--> statement-breakpoint
ALTER TABLE `cafes` ADD `popular_suppressed_at` integer;