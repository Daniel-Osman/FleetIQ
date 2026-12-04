SELECT COUNT(*) AS offending_rows FROM (
-- test: the zone dimension is the join key every consumer inherits, so it must be exactly the 260
-- zone ids taxi_zone_geom carries - compared two-way, since a missing id drops trips and an invented
-- id offers a zone that does not exist. Every zone_id the two fact marts mention must exist in the
-- dimension, and no key may be null anywhere: a null key joins to nothing and hides in GROUP BY.
WITH dim AS (
  SELECT zone_id FROM `fleetiq-analytics-2026.gold.zone_dim`
),
geom AS (
  SELECT DISTINCT zone_id FROM `bigquery-public-data.new_york_taxi_trips.taxi_zone_geom`
),
dim_count AS (
  SELECT COUNT(*) AS n FROM `fleetiq-analytics-2026.gold.zone_dim`
),
dim_only AS (
  SELECT zone_id FROM dim
  EXCEPT DISTINCT
  SELECT zone_id FROM geom
),
geom_only AS (
  SELECT zone_id FROM geom
  EXCEPT DISTINCT
  SELECT zone_id FROM dim
),
orphans AS (
  SELECT 'zone_daily' AS source, d.zone_id
  FROM (SELECT DISTINCT zone_id FROM `fleetiq-analytics-2026.gold.zone_daily`) AS d
  LEFT JOIN dim AS k ON d.zone_id = k.zone_id
  WHERE k.zone_id IS NULL
  UNION ALL
  SELECT 'zone_hour_profile', d.zone_id
  FROM (SELECT DISTINCT zone_id FROM `fleetiq-analytics-2026.gold.zone_hour_profile`) AS d
  LEFT JOIN dim AS k ON d.zone_id = k.zone_id
  WHERE k.zone_id IS NULL
),
null_keys AS (
  SELECT 'zone_dim' AS source, COUNTIF(zone_id IS NULL) AS n
  FROM `fleetiq-analytics-2026.gold.zone_dim`
  UNION ALL
  SELECT 'zone_daily', COUNTIF(service_date IS NULL OR zone_id IS NULL)
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  UNION ALL
  SELECT 'zone_hour_profile', COUNTIF(zone_id IS NULL OR day_of_week IS NULL OR hour_of_day IS NULL)
  FROM `fleetiq-analytics-2026.gold.zone_hour_profile`
)
SELECT 'zone_dim_row_count' AS problem, CONCAT('rows=', CAST(n AS STRING)) AS detail
FROM dim_count
WHERE n != 260
UNION ALL
SELECT 'zone_dim_only_vs_geom', IFNULL(zone_id, '<null>')
FROM dim_only
UNION ALL
SELECT 'geom_only_vs_zone_dim', IFNULL(zone_id, '<null>')
FROM geom_only
UNION ALL
SELECT 'zone_id_absent_from_dim', CONCAT(source, ':', IFNULL(zone_id, '<null>'))
FROM orphans
UNION ALL
SELECT 'null_key', CONCAT(source, ':', CAST(n AS STRING))
FROM null_keys
WHERE n > 0
)