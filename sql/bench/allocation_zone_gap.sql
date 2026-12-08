-- sql/bench/allocation_zone_gap.sql - one capped query: every zone gold.zone_dim has that
-- gold.zone_hour_profile does not, with the trips the accepted marts attribute to it.
--
-- THE REJECT SIDE IS NOT IN THIS STATEMENT, recorded rather than hidden:
-- silver.yellow_trips_clean and silver.yellow_trips_classified are views over
-- bronze.yellow_trips_all (279,279,726 rows of five public TLC tables). Neither the base tables
-- nor the views carry a partition or a cluster on pickup_location_id (`bq show`: no
-- timePartitioning, no clustering), so a per-zone count there reads the whole bronze: the silver
-- build measured 19,590,713,217 B processed for exactly the columns the reject CASE reads
-- (docs/costs/run-log.csv, fleetiq_20261124_050544_d38c63), 584x this file's 33,554,432 B cap.
-- The reject-side count is therefore unmeasured for now - it is never written as zero.
--
-- ACCEPTED TRIPS ARE PROVED FROM gold instead: gold.zone_daily is silver's accepted rows
-- aggregated per (service_date, zone_id) with an inner join to zone_dim. A zone that is in
-- zone_dim cannot lose an accepted row to that join, so SUM(trips) = 0 means zero accepted
-- trips. The profile's absence of the zone is the same fact at the slot grain.
--
-- Cap: 33,554,432 B (32 MiB) - zone_dim 12,454 B + zone_hour_profile 3,022,639 B, plus
-- zone_daily, read clustered by zone_id (only the one zone's blocks).
SELECT
  z.zone_id,
  z.zone_name,
  z.borough,
  (SELECT COUNT(*)
   FROM `fleetiq-analytics-2026.gold.zone_hour_profile` AS p
   WHERE p.zone_id = z.zone_id) AS profile_rows,
  (SELECT IFNULL(SUM(d.trips), 0)
   FROM `fleetiq-analytics-2026.gold.zone_daily` AS d
   WHERE d.zone_id = z.zone_id) AS accepted_trips
FROM `fleetiq-analytics-2026.gold.zone_dim` AS z
LEFT JOIN (SELECT DISTINCT zone_id FROM `fleetiq-analytics-2026.gold.zone_hour_profile`) AS ps
  ON ps.zone_id = z.zone_id
WHERE ps.zone_id IS NULL
ORDER BY z.zone_id
