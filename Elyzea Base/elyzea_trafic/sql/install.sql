-- =====================================================================
--  ELYZEA TRAFIC · tables (oxmysql / MariaDB / MySQL)
--  Facultatif : la ressource crée ces tables elle-même au démarrage.
--  Aucune table de l'ancien système (drogues_*, labs_*) n'est supprimée.
-- =====================================================================

CREATE TABLE IF NOT EXISTS `sched_properties` (
    `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    `owner_identifier` VARCHAR(60) NOT NULL,
    `property_type` VARCHAR(40) NOT NULL,            -- id de Config.Properties ou de Config.Laundering.businesses
    `coords` VARCHAR(80) NOT NULL DEFAULT '{}',      -- {"x":..,"y":..,"z":..}
    `rotation` FLOAT NOT NULL DEFAULT 0,
    `heat_level` FLOAT NOT NULL DEFAULT 0,
    `employees_json` LONGTEXT NULL,                  -- [{"id","type","name","hired","status","last"}]
    `cash_box` INT NOT NULL DEFAULT 0,               -- caisse des salaires
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY `property_type` (`property_type`),
    KEY `owner` (`owner_identifier`)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `sched_stations` (
    `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    `property_id` INT NOT NULL DEFAULT 0,
    `owner_identifier` VARCHAR(60) NOT NULL,
    `station_type` VARCHAR(20) NOT NULL,             -- pot, lamp, mixer, oven, press, shelf
    `coords` VARCHAR(80) NOT NULL,
    `heading` FLOAT NOT NULL DEFAULT 0,
    `data_json` LONGTEXT NULL,                       -- pot : stage, growth, water, fert, quality, plant, seed… ; mélangeur : auto ; labo : busyUntil
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY `property` (`property_id`),
    KEY `owner` (`owner_identifier`)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `sched_dealers` (
    `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    `owner_identifier` VARCHAR(60) NOT NULL,
    `npc_model` VARCHAR(60) NOT NULL,
    `coords` VARCHAR(80) NOT NULL,
    `heading` FLOAT NOT NULL DEFAULT 0,
    `commission_rate` FLOAT NOT NULL DEFAULT 0.25,
    `stock_json` LONGTEXT NULL,                      -- [{"item","count","meta":{strainName, strainKey, effects, quality, baseValue…}}]
    `cash_earned` INT NOT NULL DEFAULT 0,
    `loyalty` FLOAT NOT NULL DEFAULT 0.5,
    `is_active` TINYINT(1) NOT NULL DEFAULT 1,
    `spot` VARCHAR(40) NOT NULL DEFAULT '',          -- id de Config.Dealers.spots
    `group_id` INT NULL,                             -- groupe d'elyzea_illegal (dealer de groupe) ou NULL (dealer personnel)
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY `owner` (`owner_identifier`)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `sched_clients` (
    `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    `owner_identifier` VARCHAR(60) NOT NULL,
    `client_name` VARCHAR(60) NOT NULL,
    `phone_number` VARCHAR(20) NOT NULL,
    `addiction_level` FLOAT NOT NULL DEFAULT 0.1,    -- 0 à 1
    `preferred_effects_json` LONGTEXT NULL,          -- {"product":"weed","effects":["speed","glow"]}
    `max_budget` INT NOT NULL DEFAULT 200,
    `loyalty` FLOAT NOT NULL DEFAULT 0.3,            -- 0 à 1
    `last_order` INT NOT NULL DEFAULT 0,             -- horodatage unix
    KEY `owner` (`owner_identifier`)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `sched_laundering` (
    `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    `owner_identifier` VARCHAR(60) NOT NULL,
    `business_id` VARCHAR(40) NOT NULL,
    `pending_amount` INT NOT NULL DEFAULT 0,         -- argent sale en cours de blanchiment
    `started_at` DATETIME NULL,
    `finish_at` DATETIME NULL,
    `daily_limit` INT NOT NULL DEFAULT 0,
    `daily_used` INT NOT NULL DEFAULT 0,             -- remis à zéro chaque jour (jour de started_at)
    UNIQUE KEY `owner_business` (`owner_identifier`, `business_id`)
) DEFAULT CHARSET=utf8mb4;

-- Données par joueur : chaleur, variétés découvertes, prix fixés, paiements reçus hors ligne
CREATE TABLE IF NOT EXISTS `sched_players` (
    `identifier` VARCHAR(60) NOT NULL PRIMARY KEY,
    `heat` FLOAT NOT NULL DEFAULT 0,
    `products_json` LONGTEXT NULL,
    `prices_json` LONGTEXT NULL,
    `pending_cash` INT NOT NULL DEFAULT 0
) DEFAULT CHARSET=utf8mb4;
