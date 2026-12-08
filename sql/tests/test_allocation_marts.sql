-- test: the allocation engine's two marts and its frozen week window.
-- Returns the offending rows; empty = pass. Each branch names one failure the spec lists:
--   zone_sums_differ    a zone's profile SUM(trips) or SUM(gross_fare) differs from zone_daily's
--                       (both directions: a zone missing from either side is a row too);
--   zone_set_profile    a zone observed in the profile is missing from zone_dim;
--   zone_set_daily      a zone observed in zone_daily is missing from zone_dim;
--                       both are one-way (D47): zone 103 is in the dimension with zero
--                       accepted trips and no profile row, and the dimension may hold
--                       unobserved zones - an absent mart row is not invented here;
--   profile_rows        the profile row count is not 42,173;
--   block_days          a day of the 9 scoring blocks (0..8) is missing or unjudged;
--   partial_day         a day in the scoring blocks is partial by the D42 rule;
--   week_start          the 8 week starts differ from the frozen table;
--   week_start_not_monday  a frozen week start is not a Monday.
-- The D42 rule is recomputed here from its own 119-day read (2022-08-01..2022-11-27), never
-- imported from the frozen sweep: a day is partial when trips(d) < 0.10 * median of its eight
-- preceding same-weekday observations (median = mean of the 4th and 5th ordered values), judged
-- only when all eight exist.
WITH
weeks AS (
  SELECT i AS week_index, DATE_ADD(DATE '2022-10-03', INTERVAL (i - 1) * 7 DAY) AS week_start
  FROM UNNEST(GENERATE_ARRAY(1, 8)) AS i
),
daily AS (
  SELECT service_date, zone_id, trips, gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  WHERE service_date BETWEEN DATE '2022-08-01' AND DATE '2022-11-27'
),
date_totals AS (
  SELECT service_date, SUM(trips) AS trips FROM daily GROUP BY service_date
),
seq AS (
  SELECT service_date, trips,
    ARRAY_AGG(STRUCT(UNIX_DATE(service_date) AS day, trips)) OVER (
      ORDER BY UNIX_DATE(service_date)
      RANGE BETWEEN 56 PRECEDING AND 7 PRECEDING) AS prior_rows
  FROM date_totals
),
same_weekday AS (
  SELECT s.service_date, s.trips, p.trips AS prior_trips
  FROM seq AS s, UNNEST(s.prior_rows) AS p
  WHERE MOD(UNIX_DATE(s.service_date) - p.day, 7) = 0
),
prior8 AS (
  SELECT service_date, ANY_VALUE(trips) AS trips,
    ARRAY_AGG(prior_trips ORDER BY prior_trips) AS prior_values
  FROM same_weekday
  GROUP BY service_date
),
judged AS (
  SELECT service_date,
    DIV(DATE_DIFF(service_date, DATE '2022-09-26', DAY), 7) AS block,
    ARRAY_LENGTH(prior_values) = 8 AS has_eight,
    trips < 0.10 * ((prior_values[SAFE_OFFSET(3)] + prior_values[SAFE_OFFSET(4)]) / 2.0) AS is_partial
  FROM prior8
  WHERE service_date >= DATE '2022-09-26'
),
day_report AS (
  SELECT block, COUNT(*) AS n_days, COUNTIF(has_eight) AS n_judged, COUNTIF(is_partial) AS n_partial
  FROM judged
  GROUP BY block
),
profile_zone AS (
  SELECT zone_id, SUM(trips) AS trips, SUM(gross_fare) AS gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_hour_profile`
  GROUP BY zone_id
),
profile_count AS (
  SELECT COUNT(*) AS n FROM `fleetiq-analytics-2026.gold.zone_hour_profile`
),
daily_zone AS (
  SELECT zone_id, SUM(trips) AS trips, SUM(gross_fare) AS gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  GROUP BY zone_id
),
zone_dim_ids AS (
  SELECT DISTINCT zone_id FROM `fleetiq-analytics-2026.gold.zone_dim`
)
SELECT 'zone_sums_differ' AS problem, COALESCE(p.zone_id, d.zone_id) AS detail
FROM profile_zone AS p
FULL OUTER JOIN daily_zone AS d ON p.zone_id = d.zone_id
WHERE p.zone_id IS NULL OR d.zone_id IS NULL
   OR p.trips != d.trips OR p.gross_fare != d.gross_fare
UNION ALL
SELECT 'zone_set_profile', a.zone_id
FROM profile_zone AS a
LEFT JOIN zone_dim_ids AS z ON a.zone_id = z.zone_id
WHERE z.zone_id IS NULL
UNION ALL
SELECT 'zone_set_daily', a.zone_id
FROM daily_zone AS a
LEFT JOIN zone_dim_ids AS z ON a.zone_id = z.zone_id
WHERE z.zone_id IS NULL
UNION ALL
SELECT 'profile_rows', CAST(n AS STRING)
FROM profile_count
WHERE n != 42173
UNION ALL
SELECT 'block_days',
  CONCAT(CAST(b AS STRING), ' days=', CAST(COALESCE(dr.n_days, 0) AS STRING),
         ' judged=', CAST(COALESCE(dr.n_judged, 0) AS STRING))
FROM UNNEST(GENERATE_ARRAY(0, 8)) AS b
LEFT JOIN day_report AS dr ON dr.block = b
WHERE dr.block IS NULL OR dr.n_days != 7 OR dr.n_judged != 7
UNION ALL
SELECT 'partial_day', FORMAT_DATE('%F', service_date)
FROM judged
WHERE is_partial
UNION ALL
SELECT 'week_start', CAST(w.week_index AS STRING)
FROM weeks AS w
FULL OUTER JOIN (
  SELECT week_index, DATE_ADD(DATE '2022-09-26', INTERVAL 7 * week_index DAY) AS derived_start
  FROM UNNEST(GENERATE_ARRAY(1, 8)) AS week_index
) AS derived USING (week_index)
WHERE w.week_start IS NULL OR derived.derived_start IS NULL OR w.week_start != derived.derived_start
UNION ALL
SELECT 'week_start_not_monday', CAST(week_index AS STRING)
FROM weeks
WHERE EXTRACT(DAYOFWEEK FROM week_start) != 2;
