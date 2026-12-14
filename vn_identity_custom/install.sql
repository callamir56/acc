-- ============================================================
-- vn_identity_custom + vn_creator  —  database setup
-- Run ONCE on your ESX database (phpMyAdmin / HeidiSQL / mysql CLI).
-- ============================================================

-- 1) Ensure identity / skin columns exist
--    (MariaDB 10.0.2+ / MySQL 8.0.12+ support IF NOT EXISTS on columns.
--     If your engine rejects IF NOT EXISTS, run each ADD COLUMN alone
--     and ignore "Duplicate column" errors.)

ALTER TABLE `users` ADD COLUMN IF NOT EXISTS `firstname`    VARCHAR(16)  NULL DEFAULT NULL;
ALTER TABLE `users` ADD COLUMN IF NOT EXISTS `lastname`     VARCHAR(16)  NULL DEFAULT NULL;
ALTER TABLE `users` ADD COLUMN IF NOT EXISTS `dateofbirth`  VARCHAR(10)  NULL DEFAULT NULL;
ALTER TABLE `users` ADD COLUMN IF NOT EXISTS `sex`          VARCHAR(1)   NULL DEFAULT NULL;
ALTER TABLE `users` ADD COLUMN IF NOT EXISTS `height`       INT          NULL DEFAULT NULL;
ALTER TABLE `users` ADD COLUMN IF NOT EXISTS `phone_number` VARCHAR(20)  NULL DEFAULT NULL;
ALTER TABLE `users` ADD COLUMN IF NOT EXISTS `skin`         LONGTEXT     NULL DEFAULT NULL;

-- 2) Copy skin from duplicate rows onto the row that has identity data
UPDATE users u1
INNER JOIN users u2
    ON u1.identifier = u2.identifier
   AND u1.id <> u2.id
SET u1.skin = u2.skin
WHERE (u1.skin IS NULL OR u1.skin = '' OR u1.skin = 'null' OR u1.skin = '{}')
  AND (u2.skin IS NOT NULL AND u2.skin <> '' AND u2.skin <> 'null' AND u2.skin <> '{}')
  AND (u1.firstname IS NOT NULL AND u1.firstname <> '');

-- 3) Copy identity onto rows that only have a skin
UPDATE users u1
INNER JOIN users u2
    ON u1.identifier = u2.identifier
   AND u1.id <> u2.id
SET
    u1.firstname    = COALESCE(NULLIF(u1.firstname, ''), u2.firstname),
    u1.lastname     = COALESCE(NULLIF(u1.lastname, ''), u2.lastname),
    u1.dateofbirth  = COALESCE(NULLIF(u1.dateofbirth, ''), u2.dateofbirth),
    u1.sex          = COALESCE(NULLIF(u1.sex, ''), u2.sex),
    u1.height       = COALESCE(u1.height, u2.height),
    u1.phone_number = COALESCE(NULLIF(u1.phone_number, ''), u2.phone_number)
WHERE (u1.firstname IS NULL OR u1.firstname = '')
  AND (u2.firstname IS NOT NULL AND u2.firstname <> '');

-- 4) Delete leftover duplicate identifier rows (keep the highest id)
DELETE t1 FROM `users` t1
INNER JOIN `users` t2
    ON t1.`identifier` = t2.`identifier`
   AND t1.`id` < t2.`id`
WHERE t1.`identifier` IS NOT NULL
  AND t1.`identifier` <> '';

-- 5) Enforce ONE row per identifier
--    Drop non-unique index if present, then add UNIQUE.
--    Safe to re-run: errors about missing/duplicate index can be ignored.

-- DROP INDEX if it exists (MySQL 8.0 / MariaDB 10.1.4+)
-- Uncomment the next line if ALTER ADD UNIQUE fails due to an existing non-unique index:
-- ALTER TABLE `users` DROP INDEX `identifier`;

ALTER TABLE `users` ADD UNIQUE KEY `identifier` (`identifier`);
