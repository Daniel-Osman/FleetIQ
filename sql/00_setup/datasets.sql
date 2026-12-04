-- Four datasets, one region. Layer lives here, not in an object prefix.
-- Idempotent. DDL costs no query bytes; still run through scripts/bq.ps1.
CREATE SCHEMA IF NOT EXISTS `fleetiq-analytics-2026.bronze` OPTIONS (location = 'US');
CREATE SCHEMA IF NOT EXISTS `fleetiq-analytics-2026.silver` OPTIONS (location = 'US');
CREATE SCHEMA IF NOT EXISTS `fleetiq-analytics-2026.gold`   OPTIONS (location = 'US');
CREATE SCHEMA IF NOT EXISTS `fleetiq-analytics-2026.bench`  OPTIONS (location = 'US');
