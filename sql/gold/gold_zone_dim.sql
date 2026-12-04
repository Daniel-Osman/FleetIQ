-- sql/gold/gold_zone_dim.sql - the zone dimension M-02c inherits: one row per zone id, 260 of them.
-- taxi_zone_geom holds 263 rows for those 260 ids. Measured 2026-11-26 (D34): ids 56 and 103 carry
-- several rows with DIFFERENT polygons and IDENTICAL zone_name and borough - they are multi-part
-- zones, not conflicting descriptions. 103 has 3 parts, 56 has 2, and 263 - 260 = 3.
-- So the parts are unioned per id before the centroid is taken; unioning is what makes the centroid
-- describe the whole zone rather than whichever part a row happened to hold. Attributes are a
-- different matter: a zone id whose name or borough differs between rows is a real conflict, and the
-- guard below divides by zero to fail the build rather than pick one.
-- centroid_lat/centroid_lng are ST_Y/ST_X of ST_CENTROID of the union; no GEOGRAPHY leaves this table.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.gold.zone_dim`
AS
WITH parts AS (
  SELECT
    zone_id,
    zone_name,
    borough,
    ST_UNION_AGG(zone_geom) AS geom
  FROM `bigquery-public-data.new_york_taxi_trips.taxi_zone_geom`
  GROUP BY zone_id, zone_name, borough
),
proof AS (
  SELECT
    zone_id,
    COUNT(*) AS attribute_sets,
    ANY_VALUE(zone_name) AS zone_name,
    ANY_VALUE(borough) AS borough,
    ANY_VALUE(geom) AS geom
  FROM parts
  GROUP BY zone_id
)
SELECT
  p.zone_id,
  p.zone_name,
  p.borough,
  ST_Y(ST_CENTROID(p.geom)) AS centroid_lat,
  ST_X(ST_CENTROID(p.geom)) AS centroid_lng
FROM proof AS p
CROSS JOIN (
  -- The divisor is 1 only when every id carries exactly one (name, borough) attribute set. On a
  -- conflict it is 0, so the job errors on division by zero instead of picking a row. The guard is
  -- used by the WHERE below, so the engine cannot prune it away as an unused projection.
  SELECT CAST(1 / IF(COUNTIF(attribute_sets <> 1) = 0, 1, 0) AS INT64) AS attribute_guard
  FROM proof
) AS g
WHERE g.attribute_guard = 1;