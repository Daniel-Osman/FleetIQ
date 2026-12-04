-- sql/gold/gold_zone_daily.sql — one row per (service_date, zone_id), partitioned by date, clustered by zone.
-- Attributes and centroids come from gold.zone_dim, built first, so the join key M-02c inherits is the
-- only place a zone is described. No GEOGRAPHY column: the report ships centroid lat/long and a
-- polygon stays a connector question (SPEC-geographic-demand-intelligence.md).
-- The join is inner: silver already rejects a pickup whose zone is absent from the dimension, so a
-- lost row here would be a lost trip, not an absent attribute.
-- service_date is silver's; never re-derive it from the raw timestamp.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.gold.zone_daily`
PARTITION BY service_date
CLUSTER BY zone_id
AS
SELECT
  s.service_date,
  d.zone_id,
  d.zone_name,
  d.borough,
  COUNT(*) AS trips,
  CAST(SUM(s.fare_amount) AS NUMERIC) AS gross_fare,
  d.centroid_lat,
  d.centroid_lng
FROM `fleetiq-analytics-2026.silver.yellow_trips_clean` AS s
JOIN `fleetiq-analytics-2026.gold.zone_dim` AS d
  ON s.pickup_location_id = d.zone_id
GROUP BY s.service_date, d.zone_id, d.zone_name, d.borough, d.centroid_lat, d.centroid_lng;
