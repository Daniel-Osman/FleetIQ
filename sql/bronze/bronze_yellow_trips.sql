-- bronze.yellow_trips_all — the public shards read in place, one literal year per branch.
-- Nothing is copied. A date filter prunes nothing here; that is the point of the benchmark.
CREATE OR REPLACE VIEW `fleetiq-analytics-2026.bronze.yellow_trips_all` AS
SELECT 2018 AS source_year, * FROM `bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2018`
UNION ALL
SELECT 2019 AS source_year, * FROM `bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2019`
UNION ALL
SELECT 2020 AS source_year, * FROM `bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2020`
UNION ALL
SELECT 2021 AS source_year, * FROM `bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2021`
UNION ALL
SELECT 2022 AS source_year, * FROM `bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2022`;
