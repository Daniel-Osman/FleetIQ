-- sql/exports/zone_centroids.sql - one capped query that supplies the geographic section's zone
-- positions (M-06 / Arc C, section 02). No tiles, no basemap: a schematic scatter needs only a
-- point per zone. The centroids are the TLC zone lookup's polygon centroids, unioned per zone id
-- before the centroid (docs/model/dictionary.md, gold.zone_dim), not a new measurement.
-- 260 rows, one per zone, ordered by zone_id so the capture is stable.
SELECT zone_id, zone_name, borough, centroid_lat, centroid_lng
FROM `fleetiq-analytics-2026.gold.zone_dim`
ORDER BY zone_id
