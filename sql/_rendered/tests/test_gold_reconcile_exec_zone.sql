SELECT COUNT(*) AS offending_rows FROM (
-- test: the two daily marts agree per service_date. exec_daily is one row per date and zone_daily
-- is one row per (date, zone), so summing zone_daily over a date must reproduce the executive row -
-- trips and fare. Both directions: a date only in one side is a failure too, which is what catches
-- a lost or an invented day. Money is NUMERIC on both sides, summed exactly.
WITH z AS (
  SELECT service_date, SUM(trips) AS trips, SUM(gross_fare) AS gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  GROUP BY service_date
),
e AS (
  SELECT service_date, trips, gross_fare
  FROM `fleetiq-analytics-2026.gold.exec_daily`
)
SELECT
  CASE
    WHEN e.service_date IS NULL THEN 'date_missing_from_exec'
    WHEN z.service_date IS NULL THEN 'date_missing_from_zone'
    ELSE 'value_differs'
  END AS problem,
  COALESCE(z.service_date, e.service_date) AS service_date,
  z.trips AS zone_trips,
  e.trips AS exec_trips,
  z.gross_fare AS zone_fare,
  e.gross_fare AS exec_fare
FROM z
FULL OUTER JOIN e ON z.service_date = e.service_date
WHERE e.service_date IS NULL
   OR z.service_date IS NULL
   OR z.trips != e.trips
   OR z.gross_fare != e.gross_fare
)