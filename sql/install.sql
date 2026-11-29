-- bt-inventory — run once against your FiveM database.

CREATE TABLE IF NOT EXISTS `bt_inventory_players` (
    `identifier`  VARCHAR(100) NOT NULL,
    `inventory`   LONGTEXT NULL,
    `locks`       TEXT NULL,
    `updated_at`  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `bt_inventory_stashes` (
    `id`          VARCHAR(190) NOT NULL,
    `label`       VARCHAR(100) NULL,
    `owner`       VARCHAR(100) NULL,
    `inventory`   LONGTEXT NULL,
    `updated_at`  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `owner_idx` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `bt_inventory_containers` (
    `id`          VARCHAR(100) NOT NULL,
    `item`        VARCHAR(100) NOT NULL,
    `inventory`   LONGTEXT NULL,
    `updated_at`  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
