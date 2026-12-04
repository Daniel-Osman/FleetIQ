-- silver.yellow_trips_clean — accepted trips only. One definition of "valid" in the warehouse.
CREATE OR REPLACE VIEW `fleetiq-analytics-2026.silver.yellow_trips_clean` AS
SELECT * EXCEPT (reject_rule)
FROM `fleetiq-analytics-2026.silver.yellow_trips_classified`
WHERE reject_rule IS NULL;
