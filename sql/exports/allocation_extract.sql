-- sql/exports/allocation_extract.sql - one capped query, ONE CELL, that supplies
-- site/data/allocation.json (SPEC-allocation-engine.md revision 2, B2/B3/B4).
-- The document is built in BigQuery with TO_JSON_STRING(STRUCT(...)) and written verbatim by the
-- caller. One row and one column means the client's 10,000-row display limit cannot cut it.
--
-- CAPTURE - three outcomes that are never conflated (spec B2):
--   1. a non-zero wrapper exit is a query error: stop, write nothing, record the job id and the
--      unreadable bill as unreadable, never as zero;
--   2. the wrapper prints CSV: parse it with a CSV reader, never a comma split;
--   3. zero data rows (a header alone) means this verify block refused: stop, do not write;
--   4. more than one row or field is a contract violation: stop;
--   5. exactly one row and field: parse it as JSON as a validation, then measure its UTF-8 byte
--      length; above 2,097,152 B (2 MiB) stop;
--   6. otherwise write the field text byte-for-byte as UTF-8 without BOM.
-- The job id, sql_sha256 (the stamped body hash, trailing whitespace trimmed) and payload_sha256
-- (the written file's hash) are recorded together in docs/costs/allocation.md and the ledger.
--
-- WHAT IT EMITS: source, is_modelled, unit, apportionment, max_n, strategies, capacity, baseline and
-- fare-basis labels, zones (260), slots (five parallel primitive arrays, 42,173 each), reference (the
-- peak slot at N = 200, three strategy vectors), backtest (8 week starts, 42 N stops, 126 aggregate
-- rows) and limits. BigQuery has no ARRAY<ARRAY>: slots are columnar arrays of primitives and every
-- other block is an array of structs.
--
-- DEMAND IS INDEPENDENT OF THE ALLOCATION. The backtest allocates over W-1's zone universe (Z_alloc,
-- which is also the sum-to-N universe) and LEFT JOINs W's demand; the denominator demand_W is W's
-- own row-only total, so a W-only zone raises the denominator without being servable. An inner join
-- would return 100/100 = 1.0 for the reviewer's 100-served / 100-W-only case; this returns 0.5.
--
-- EXACT APPORTIONMENT. Largest remainder over exact rational quotas: base = DIV(N*w, W),
-- rem = MOD(N*w, W), seats = N - SUM(base), rank by (rem DESC, zone_id ASC as STRING). All in
-- NUMERIC. The bound MAX(W) <= DIV(10^29-1, max_n) - the division form of max_n * MAX(W) < 1e29 - is
-- checked per unit BEFORE DIV/MOD: a unit failing it is dropped before the division, and verify
-- counts it, so no payload is emitted. It is never written as a product, because the product can
-- overflow the very type it checks (10^25 * 10^4 = 10^29 is past NUMERIC's maximum and errors
-- instead of rejecting). W = 0 (a slot or a strategy with no weight) uses divisor 1, allocates 0
-- and is marked empty - never a division by zero and never SUM(alloc) = N.
--
-- TEXTUAL REFERENCES AND THE CAP. Each base table is named once below: zone_hour_profile in
-- `profile_rows`, zone_daily in `daily`, zone_dim in `zones`. A CTE reference is not a guaranteed
-- shared scan, so the paths are counted: the profile is reached through the arrays and the zip
-- check; zone_daily through the D42 read, the week aggregate and the zone-set check; zone_dim
-- through the dictionary, the slot index and the checks (12,454 B, negligible at any count). The
-- spec's cap table assumes 2 inlined scans of profile and zone_daily; this query's worst case for
-- zone_daily is higher, and it stays inside the 96 MiB guard because zone_daily is pruned to the
-- 119-day service_date range and the profile read is pruned to the needed columns. The guard is
-- the check that decides, not this comment.
--
-- c = 100 trips per vehicle per week is a stated assumption, not a measurement; served_fare is
-- imputed (W's zone mean fare on served trips), never realized fare.

WITH
params AS (
  SELECT
    CAST(200 AS INT64) AS reference_n,
    CAST(10000 AS INT64) AS max_n,
    CAST(100 AS INT64) AS capacity,
    -- NUMERIC holds 29 integer digits: its maximum is 10^29 - 10^-9, so 10^29 - 1 is the largest
    -- integer it holds. The bound checks divide by max_n and compare against this - never
    -- multiply, because max_n * W can overflow NUMERIC while it is being checked.
    CAST('99999999999999999999999999999' AS NUMERIC) AS numeric_max_int
),
strategies AS (
  SELECT strategy FROM UNNEST(['balanced', 'volume', 'yield']) AS strategy
),

-- The 8 frozen Monday-Sunday scoring weeks (spec B3): W starts 2022-10-03 and steps 7 days.
weeks AS (
  SELECT i AS week_index, DATE_ADD(DATE '2022-10-03', INTERVAL (i - 1) * 7 DAY) AS week_start
  FROM UNNEST(GENERATE_ARRAY(1, 8)) AS i
),
-- Block b is W of week b and W-1 of week b+1; blocks 0..8 are the 9 weeks the scoring window spans.
block_roles AS (
  SELECT b AS block, b AS week_index, 'W' AS role FROM UNNEST(GENERATE_ARRAY(1, 8)) AS b
  UNION ALL
  SELECT b, b + 1, 'W-1' FROM UNNEST(GENERATE_ARRAY(0, 7)) AS b
),

-- ============================================================================================
-- Slots from gold.zone_hour_profile, the page dictionary from gold.zone_dim, and the peak slot.
-- ============================================================================================
-- The dictionary is the dimension, not the profile: zone 103 has zero accepted pickups in
-- 2017-2022, so the sparse profile omits it, and the page still needs all 260 entries to pivot it
-- to zero. zone_index is the dictionary position, ordered by zone_id as STRING - the tie-break.
zones AS (
  SELECT zone_id, zone_name, borough,
    DENSE_RANK() OVER (ORDER BY zone_id) - 1 AS zone_index
  FROM `fleetiq-analytics-2026.gold.zone_dim`
),
profile_rows AS (
  SELECT
    p.zone_id, p.day_of_week, p.hour_of_day, p.trips, p.gross_fare,
    -- slot_i is the offset of this row in every slots array: one order, dow then hour then zone.
    ROW_NUMBER() OVER (ORDER BY p.day_of_week, p.hour_of_day, p.zone_id) - 1 AS slot_i,
    -- -1 only if the profile held a zone the dimension does not; the zones checks count it.
    COALESCE(z.zone_index, -1) AS zone_index
  FROM `fleetiq-analytics-2026.gold.zone_hour_profile` AS p
  LEFT JOIN zones AS z ON z.zone_id = p.zone_id
),
-- The five slots arrays, built from one CTE in one order, so their alignment is structural.
slot_arrays AS (
  SELECT
    ARRAY_AGG(day_of_week ORDER BY slot_i) AS day_of_week,
    ARRAY_AGG(hour_of_day ORDER BY slot_i) AS hour_of_day,
    ARRAY_AGG(zone_index ORDER BY slot_i) AS zone_index,
    ARRAY_AGG(trips ORDER BY slot_i) AS trips,
    ARRAY_AGG(gross_fare ORDER BY slot_i) AS gross_fare,
    -- Display precision only: the SQL keeps NUMERIC everywhere; the JSON boundary casts.
    ARRAY_AGG(CAST(gross_fare AS FLOAT64) ORDER BY slot_i) AS gross_fare_float
  FROM profile_rows
),
-- The arrays unzipped back by offset. gross_fare stays NUMERIC here: only the JSON boundary casts.
array_rows AS (
  SELECT
    i,
    sa.day_of_week[OFFSET(i)] AS day_of_week,
    sa.hour_of_day[OFFSET(i)] AS hour_of_day,
    sa.zone_index[OFFSET(i)] AS zone_index,
    sa.trips[OFFSET(i)] AS trips,
    sa.gross_fare[OFFSET(i)] AS gross_fare
  FROM slot_arrays AS sa, UNNEST(sa.day_of_week) AS x WITH OFFSET AS i
),
-- Verify 2: every profile row has a slot at its offset and every field round-trips exactly.
zip_check AS (
  SELECT
    COUNTIF(
      a.i IS NULL
      OR a.day_of_week != p.day_of_week
      OR a.hour_of_day != p.hour_of_day
      OR a.zone_index != p.zone_index
      OR a.trips != p.trips
      OR a.gross_fare != p.gross_fare) AS n_bad,
    COUNT(*) AS n_rows
  FROM profile_rows AS p
  LEFT JOIN array_rows AS a ON a.i = p.slot_i
),
slot_totals AS (
  SELECT day_of_week, hour_of_day, SUM(trips) AS trips, SUM(gross_fare) AS gross_fare
  FROM array_rows
  GROUP BY day_of_week, hour_of_day
),
peak_slot AS (
  SELECT day_of_week, hour_of_day
  FROM slot_totals
  ORDER BY trips DESC, day_of_week, hour_of_day
  LIMIT 1
),

-- ============================================================================================
-- Reference: the peak slot at N = 200, all three strategies.
-- ============================================================================================
ref_zone_rows AS (
  SELECT
    z.zone_id, ar.trips AS d, ar.gross_fare AS r,
    SUM(ar.trips) OVER () AS slot_d,
    SUM(ar.gross_fare) OVER () AS slot_r
  FROM array_rows AS ar
  JOIN peak_slot AS p USING (day_of_week, hour_of_day)
  JOIN zones AS z ON z.zone_index = ar.zone_index
),
ref_weights AS (
  SELECT
    s.strategy, z.zone_id, z.d, z.r, z.slot_d, z.slot_r,
    -- slot_r = 0 with slot_d > 0: yield is all-zero (empty); balanced falls back to the volume
    -- share, the only defined share. volume is unaffected.
    CASE s.strategy
      WHEN 'volume' THEN CAST(z.d AS NUMERIC)
      WHEN 'yield' THEN z.r
      ELSE IF(z.slot_r = 0, CAST(z.d AS NUMERIC), z.d * z.slot_r + z.r * z.slot_d)
    END AS w
  FROM ref_zone_rows AS z
  CROSS JOIN strategies AS s
),
ref_weighted AS (
  SELECT *, SUM(w) OVER (PARTITION BY strategy) AS w_total
  FROM ref_weights
),
ref_input AS (
  SELECT w.strategy, w.zone_id, w.w, w.w_total, p.reference_n AS n
  FROM ref_weighted AS w
  CROSS JOIN params AS p
  -- The scale check, per unit, before any DIV/MOD, in the division form so it can never overflow
  -- the NUMERIC it is checking. With M = 10^29 - 1 and integers w >= 0, n >= 1:
  --   w <= DIV(M, n)  iff  w <= floor(M/n)  iff  w * n <= M,
  -- so this is exactly `w * n < 1e29` for an integer product, and neither side overflows: no
  -- product is formed, and DIV(M, n) <= M is representable. n = max_n is a stop, a small positive
  -- integer (<= 10,000), so the divisor is exact; max_n = 0 is explicit because the bound is
  -- vacuous then. w_total can carry up to 9 fractional digits: the division form is then at most
  -- stricter (w <= floor(M/n) implies w * n <= M), never looser. max_n * MAX(weight) < 1e29 is
  -- equivalent to this holding on every row.
  WHERE IF(p.max_n = 0, TRUE, w.w_total <= DIV(p.numeric_max_int, CAST(p.max_n AS NUMERIC)))
),
ref_base AS (
  SELECT strategy, zone_id, w, w_total, n,
    DIV(n * w, IF(w_total = 0, 1, w_total)) AS base,
    MOD(n * w, IF(w_total = 0, 1, w_total)) AS rem
  FROM ref_input
),
ref_ranked AS (
  SELECT *,
    SUM(base) OVER (PARTITION BY strategy) AS base_total,
    ROW_NUMBER() OVER (PARTITION BY strategy ORDER BY rem DESC, zone_id) AS rnk
  FROM ref_base
),
ref_alloc AS (
  SELECT strategy, zone_id, base, rem, base_total, rnk,
    IF(w_total = 0, 0, base + IF(rnk <= n - base_total, 1, 0)) AS alloc,
    w_total = 0 AS is_empty
  FROM ref_ranked
),
-- Long form, one row per (strategy, zone), for every check below.
ref_vector AS (
  SELECT w.strategy, w.zone_id, w.w, w.w_total, p.reference_n AS n,
    COALESCE(a.alloc, 0) AS alloc,
    COALESCE(a.is_empty, w.w_total = 0) AS is_empty,
    COALESCE(a.base, 0) AS base,
    COALESCE(a.rem, 0) AS rem,
    COALESCE(a.base_total, 0) AS base_total,
    COALESCE(a.rnk, 0) AS rnk
  FROM ref_weighted AS w
  LEFT JOIN ref_alloc AS a ON a.strategy = w.strategy AND a.zone_id = w.zone_id
  CROSS JOIN params AS p
),
-- Independent recompute of the rule: rank by counting beats, not by ROW_NUMBER.
ref_recheck AS (
  SELECT a.strategy, a.zone_id, a.alloc,
    IF(a.w_total = 0, 0,
      a.base + IF(
        COUNTIF(b.rem > a.rem OR (b.rem = a.rem AND b.zone_id < a.zone_id)) < a.n - a.base_total,
        1, 0)) AS alloc2
  FROM ref_vector AS a
  JOIN ref_vector AS b USING (strategy)
  GROUP BY a.strategy, a.zone_id, a.alloc, a.w_total, a.base, a.rem, a.base_total, a.n
),
ref_pivot AS (
  -- All 260 zones, in zones order: a zone absent from the peak slot gets weight 0 and no vehicle.
  SELECT z.zone_id,
    CAST(COALESCE(MAX(IF(v.strategy = 'balanced', v.alloc, NULL)), 0) AS INT64) AS balanced,
    CAST(COALESCE(MAX(IF(v.strategy = 'volume', v.alloc, NULL)), 0) AS INT64) AS volume,
    CAST(COALESCE(MAX(IF(v.strategy = 'yield', v.alloc, NULL)), 0) AS INT64) AS yield
  FROM zones AS z
  LEFT JOIN ref_vector AS v ON v.zone_id = z.zone_id
  GROUP BY z.zone_id
),
ref_empty AS (
  SELECT DISTINCT strategy FROM ref_weighted WHERE w_total = 0
),

-- ============================================================================================
-- Weekly demand from gold.zone_daily (one textual reference): 119 days, 2022-08-01..2022-11-27,
-- the 9 scoring weeks plus the 56 days the D42 rule needs for its earliest scored day.
-- ============================================================================================
daily AS (
  SELECT service_date, zone_id, trips, gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  WHERE service_date BETWEEN DATE '2022-08-01' AND DATE '2022-11-27'
),
-- D42 recomputed locally from this read, never imported from the frozen sweep: a day is partial
-- when trips(d) < 0.10 * median of its eight preceding same-weekday observations, the median over
-- eight taken as the mean of the 4th and 5th ordered values, and judged only when all eight exist.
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
-- Flattened and grouped rather than a correlated array subquery: BigQuery refuses some correlated
-- subqueries over CTE columns, and this shape is plain joins and aggregates.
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
  SELECT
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
-- Per (block, zone) sums. Block b is W of week b and W-1 of week b+1.
week_agg AS (
  SELECT
    DIV(DATE_DIFF(service_date, DATE '2022-09-26', DAY), 7) AS block,
    zone_id, SUM(trips) AS d, SUM(gross_fare) AS r
  FROM daily
  WHERE service_date >= DATE '2022-09-26'
  GROUP BY block, zone_id
),
week_role AS (
  SELECT br.week_index, br.role, wa.zone_id, wa.d, wa.r,
    SUM(wa.d) OVER (PARTITION BY br.week_index, br.role) AS week_d_total,
    SUM(wa.r) OVER (PARTITION BY br.week_index, br.role) AS week_r_total,
    -- W's row-only demand, carried on every row of the week; independent of any allocation.
    SUM(IF(br.role = 'W', wa.d, 0)) OVER (PARTITION BY br.week_index) AS demand_w
  FROM week_agg AS wa
  JOIN block_roles AS br ON br.block = wa.block
),
-- W and W-1 pivoted onto one row per (week, zone): one reference to week_role.
weekly_zone AS (
  SELECT
    week_index, zone_id,
    SUM(IF(role = 'W-1', d, 0)) AS d_w1,
    SUM(IF(role = 'W-1', r, 0)) AS r_w1,
    MAX(IF(role = 'W-1', week_d_total, NULL)) AS w1_d_total,
    MAX(IF(role = 'W-1', week_r_total, NULL)) AS w1_r_total,
    SUM(IF(role = 'W', d, 0)) AS d_w,
    SUM(IF(role = 'W', r, 0)) AS r_w,
    MAX(IF(role = 'W-1', 1, 0)) AS in_w1,
    MAX(demand_w) AS demand_w
  FROM week_role
  GROUP BY week_index, zone_id
),
strategy_weights AS (
  SELECT
    s.strategy, z.week_index, z.zone_id,
    z.d_w1, z.r_w1, z.w1_d_total, z.w1_r_total,
    z.d_w, z.r_w, SAFE_DIVIDE(z.r_w, z.d_w) AS y_w, z.demand_w,
    CASE s.strategy
      WHEN 'volume' THEN CAST(z.d_w1 AS NUMERIC)
      WHEN 'yield' THEN z.r_w1
      ELSE IF(z.w1_r_total = 0, CAST(z.d_w1 AS NUMERIC),
        z.d_w1 * z.w1_r_total + z.r_w1 * z.w1_d_total)
    END AS w
  FROM weekly_zone AS z
  CROSS JOIN strategies AS s
  WHERE z.in_w1 = 1
),
-- The baseline in its own CTE from its own expression - proportional to last week's volume - not
-- aliased to the volume strategy. It equals volume mathematically; that equality is the wiring
-- control, and a swap in either CTE breaks the exact integer check.
base_weights AS (
  SELECT
    'baseline' AS strategy, week_index, zone_id,
    d_w1, r_w1, w1_d_total, w1_r_total,
    d_w, r_w, SAFE_DIVIDE(r_w, d_w) AS y_w, demand_w,
    CAST(d_w1 AS NUMERIC) AS w
  FROM weekly_zone
  WHERE in_w1 = 1
),
weight_union AS (
  SELECT * FROM strategy_weights
  UNION ALL
  SELECT * FROM base_weights
),
week_weighted AS (
  SELECT *, SUM(w) OVER (PARTITION BY week_index, strategy) AS w_total
  FROM weight_union
),

-- The page's slider stops 50..1,000 step 25 (39) plus 2,500, 5,000 and 10,000: 42 values.
n_stops AS (
  SELECT n FROM UNNEST(GENERATE_ARRAY(50, 1000, 25)) AS n
  UNION ALL SELECT 2500
  UNION ALL SELECT 5000
  UNION ALL SELECT 10000
),

-- ============================================================================================
-- Backtest: allocate N over W-1, LEFT JOIN W's demand, score.
-- ============================================================================================
bt_input AS (
  SELECT w.week_index, w.strategy, s.n, w.zone_id, w.w, w.w_total,
    w.d_w, w.y_w, w.demand_w, p.capacity
  FROM week_weighted AS w
  CROSS JOIN n_stops AS s
  CROSS JOIN params AS p
  -- The baseline is scored by its own CTE below; it is not a fourth strategy in this path.
  -- Same overflow-safe bound as ref_input: w_total <= DIV(M, max_n), never a product.
  WHERE w.strategy != 'baseline'
    AND IF(p.max_n = 0, TRUE, w.w_total <= DIV(p.numeric_max_int, CAST(p.max_n AS NUMERIC)))
),
bt_base AS (
  SELECT *,
    DIV(n * w, IF(w_total = 0, 1, w_total)) AS base,
    MOD(n * w, IF(w_total = 0, 1, w_total)) AS rem
  FROM bt_input
),
bt_ranked AS (
  SELECT *,
    SUM(base) OVER (PARTITION BY week_index, strategy, n) AS base_total,
    ROW_NUMBER() OVER (PARTITION BY week_index, strategy, n ORDER BY rem DESC, zone_id) AS rnk
  FROM bt_base
),
-- One row per (week, strategy, N, zone of Z_alloc), including the empty strategies (alloc 0).
bt_alloc AS (
  SELECT week_index, strategy, n, zone_id, w_total, d_w, y_w, demand_w, capacity,
    IF(w_total = 0, 0, base + IF(rnk <= n - base_total, 1, 0)) AS alloc,
    w_total = 0 AS is_empty
  FROM bt_ranked
),
bt_served AS (
  SELECT
    week_index, strategy, n,
    CAST(SUM(LEAST(COALESCE(d_w, 0), capacity * alloc)) AS INT64) AS served,
    SUM(LEAST(COALESCE(d_w, 0), capacity * alloc) * COALESCE(y_w, 0)) AS served_fare,
    MAX(demand_w) AS demand,
    COUNTIF((w_total = 0) != is_empty) AS bad_empty
  FROM bt_alloc
  GROUP BY week_index, strategy, n
),
-- The baseline's own vector and score, its own DIV/MOD, never aliased.
base_input AS (
  SELECT b.week_index, s.n, b.zone_id, b.w, b.w_total, b.d_w, b.y_w, p.capacity
  FROM week_weighted AS b
  CROSS JOIN n_stops AS s
  CROSS JOIN params AS p
  WHERE b.strategy = 'baseline'
    AND IF(p.max_n = 0, TRUE, b.w_total <= DIV(p.numeric_max_int, CAST(p.max_n AS NUMERIC)))
),
base_quota AS (
  SELECT *, DIV(n * w, IF(w_total = 0, 1, w_total)) AS quota_base,
    MOD(n * w, IF(w_total = 0, 1, w_total)) AS quota_rem
  FROM base_input
),
base_ranked AS (
  SELECT *,
    SUM(quota_base) OVER (PARTITION BY week_index, n) AS base_total,
    ROW_NUMBER() OVER (PARTITION BY week_index, n ORDER BY quota_rem DESC, zone_id) AS rnk
  FROM base_quota
),
base_alloc AS (
  SELECT week_index, n, zone_id, d_w, y_w, capacity,
    IF(w_total = 0, 0, quota_base + IF(rnk <= n - base_total, 1, 0)) AS alloc
  FROM base_ranked
),
base_served AS (
  SELECT week_index, n,
    CAST(SUM(LEAST(COALESCE(d_w, 0), capacity * alloc)) AS INT64) AS served_base,
    SUM(LEAST(COALESCE(d_w, 0), capacity * alloc) * COALESCE(y_w, 0)) AS fare_base
  FROM base_alloc
  GROUP BY week_index, n
),
bt_scored AS (
  SELECT s.week_index, s.strategy, s.n,
    s.served, s.served_fare, s.demand,
    b.served_base, b.fare_base,
    SAFE_DIVIDE(s.served, s.demand) AS capture,
    SAFE_DIVIDE(b.served_base, s.demand) AS capture_base,
    s.served - b.served_base AS served_delta,
    s.served_fare - b.fare_base AS fare_delta
  FROM bt_served AS s
  JOIN base_served AS b USING (week_index, n)
  WHERE s.strategy != 'baseline'
),
bt_agg AS (
  SELECT n, strategy,
    AVG(capture) AS capture_mean,
    MIN(capture) AS capture_min,
    MAX(capture) AS capture_max,
    CAST(AVG(served_fare) AS FLOAT64) AS fare_mean,
    AVG(capture - capture_base) AS delta_capture_mean,
    CAST(AVG(fare_delta) AS FLOAT64) AS delta_fare_mean,
    CAST(MIN(fare_delta) AS FLOAT64) AS delta_fare_min,
    CAST(MAX(fare_delta) AS FLOAT64) AS delta_fare_max,
    -- Exact and capture-only: the sign of the integer served delta, never of a ratio or the fare.
    COUNTIF(served_delta > 0) AS weeks_better,
    COUNTIF(served_delta < 0) AS weeks_worse,
    COUNTIF(served_delta = 0) AS weeks_tied
  FROM bt_scored
  GROUP BY n, strategy
),

-- ============================================================================================
-- verify: every check the spec lists. bad = 0 is required before the SELECT emits.
-- ============================================================================================
checks AS (
  -- 1. zones: the dimension dictionary is 260 distinct ids; no mart read holds a zone outside it;
  --    every zone the 119-day window serves is in the profile. A zone absent from the profile is
  --    unobserved (zone 103), never an error, so neither check is set equality.
  SELECT 'zones_count' AS check_name, COUNT(*) AS n_bad
  FROM (SELECT COUNT(*) AS n, COUNT(DISTINCT zone_id) AS n_distinct FROM zones) AS zc
  WHERE n != 260 OR n_distinct != 260
  UNION ALL
  SELECT 'zones_vs_profile', COUNT(*)
  FROM (SELECT DISTINCT zone_id FROM profile_rows) AS p
  LEFT JOIN zones AS z ON z.zone_id = p.zone_id
  WHERE z.zone_id IS NULL
  UNION ALL
  SELECT 'zones_vs_daily', COUNT(*)
  FROM (SELECT DISTINCT zone_id FROM daily) AS d
  LEFT JOIN (SELECT DISTINCT zone_id FROM profile_rows) AS p ON p.zone_id = d.zone_id
  WHERE p.zone_id IS NULL
  -- 2. slot arrays: each the profile's own row count, and the zip reproduces every field.
  UNION ALL
  SELECT 'slots_len', COUNT(*)
  FROM (
    SELECT
      ARRAY_LENGTH(day_of_week) AS a, ARRAY_LENGTH(hour_of_day) AS b,
      ARRAY_LENGTH(zone_index) AS c, ARRAY_LENGTH(trips) AS d,
      ARRAY_LENGTH(gross_fare) AS e, z.n_rows
    FROM slot_arrays CROSS JOIN zip_check AS z) AS sl
  WHERE a != n_rows OR b != n_rows OR c != n_rows OR d != n_rows OR e != n_rows
  UNION ALL
  SELECT 'zip', n_bad FROM zip_check WHERE n_bad != 0
  -- 3. one zone per slot, day in 1..7, hour in 0..23, zone index inside the dictionary.
  UNION ALL
  SELECT 'slot_duplicate', COUNT(*)
  FROM (
    SELECT day_of_week, hour_of_day, zone_index
    FROM array_rows
    GROUP BY day_of_week, hour_of_day, zone_index
    HAVING COUNT(*) > 1) AS sd
  UNION ALL
  SELECT 'slot_range', COUNT(*)
  FROM array_rows
  WHERE day_of_week NOT BETWEEN 1 AND 7 OR hour_of_day NOT BETWEEN 0 AND 23
     OR zone_index NOT BETWEEN 0 AND 259
  -- 4. reference per strategy: sum, zero weights, the empty mark, and the rule recomputed.
  UNION ALL
  SELECT 'ref_sum', COUNT(*)
  FROM (
    SELECT strategy, SUM(alloc) AS s, ANY_VALUE(w_total) AS w_total
    FROM ref_vector GROUP BY strategy) AS rs
  WHERE s != IF(w_total = 0, 0, 200)
  UNION ALL
  SELECT 'ref_zero_weight', COUNTIF(alloc > 0 AND w = 0) FROM ref_vector
  UNION ALL
  SELECT 'ref_empty_mark', COUNTIF((w_total = 0) != is_empty) FROM ref_vector
  UNION ALL
  SELECT 'ref_recompute', COUNTIF(alloc != alloc2) FROM ref_recheck
  -- 5. the frozen weeks: 8 of them, and every W/W-1 day present and judged, none partial.
  UNION ALL
  SELECT 'weeks_count', COUNT(*) FROM weeks WHERE week_index NOT BETWEEN 1 AND 8
  UNION ALL
  SELECT 'week_days', COUNT(*)
  FROM UNNEST(GENERATE_ARRAY(0, 8)) AS b
  LEFT JOIN day_report AS dr ON dr.block = b
  WHERE dr.block IS NULL OR dr.n_days != 7 OR dr.n_judged != 7
  UNION ALL
  SELECT 'week_partial', COUNTIF(n_partial != 0) FROM day_report
  -- 6. backtest: exact sums, empty mark, served bounds, independent demand.
  UNION ALL
  SELECT 'bt_sum', COUNT(*)
  FROM (
    SELECT week_index, strategy, n, SUM(alloc) AS s, ANY_VALUE(w_total) AS w_total
    FROM bt_alloc GROUP BY week_index, strategy, n) AS bs
  WHERE s != IF(w_total = 0, 0, n)
  UNION ALL
  SELECT 'bt_empty_mark', SUM(bad_empty) FROM bt_served
  UNION ALL
  SELECT 'bt_bounds', COUNT(*)
  FROM bt_served
  WHERE served < 0 OR served > demand OR demand <= 0
  UNION ALL
  SELECT 'bt_demand', COUNT(*)
  FROM bt_served AS s
  JOIN (SELECT week_index, SUM(d_w) AS w_total FROM weekly_zone GROUP BY week_index) AS t
    USING (week_index)
  WHERE s.demand != t.w_total
  -- 7. the volume strategy and the baseline are the same rule: the integer served totals equal.
  UNION ALL
  SELECT 'bt_control', COUNT(*)
  FROM bt_served AS v
  JOIN base_served AS b USING (week_index, n)
  WHERE v.strategy = 'volume' AND v.served != b.served_base
  -- 8. the NUMERIC bound, on both weight sides, in the same division form as ref_input - the
  --    count of units the gates drop, so a rejected unit still refuses the payload.
  UNION ALL
  SELECT 'numeric_bound', COUNT(*)
  FROM (
    SELECT w_total FROM ref_weighted
    UNION ALL
    SELECT w_total FROM week_weighted) AS w
  CROSS JOIN params AS p
  WHERE p.max_n != 0 AND w.w_total > DIV(p.numeric_max_int, CAST(p.max_n AS NUMERIC))
),
verify AS (
  SELECT SUM(n_bad) AS bad FROM checks
)
SELECT TO_JSON_STRING(STRUCT(
  'fleetiq-analytics-2026.gold.zone_hour_profile + fleetiq-analytics-2026.gold.zone_daily' AS source,
  TRUE AS is_modelled,
  'vehicles per zone in one (day_of_week, hour_of_day) slot' AS unit,
  'largest remainder over exact rational quotas; ties by zone_id ascending (STRING)' AS apportionment,
  p.max_n,
  ['balanced', 'volume', 'yield'] AS strategies,
  p.capacity AS capacity_trips_per_vehicle_week,
  'proportional to W-1 trips (the volume strategy)' AS backtest_baseline,
  'served trips x W\'s zone mean fare - imputed, not realized' AS backtest_fare_basis,
  ARRAY(SELECT AS STRUCT zone_id, zone_name, borough FROM zones ORDER BY zone_id) AS zones,
  (SELECT AS STRUCT
      sa.day_of_week,
      sa.hour_of_day,
      sa.zone_index,
      sa.trips,
      sa.gross_fare_float AS gross_fare
   FROM slot_arrays AS sa) AS slots,
  -- No outer reference inside the subquery: params is cross joined again as p2. `empty` is an
  -- addition to B4's fields: the strategies with W = 0, which the page shows as an empty state.
  (SELECT AS STRUCT
      [pk.day_of_week, pk.hour_of_day] AS slot,
      p2.reference_n AS n,
      (SELECT AS STRUCT
          ARRAY(SELECT balanced FROM ref_pivot ORDER BY zone_id) AS balanced,
          ARRAY(SELECT volume FROM ref_pivot ORDER BY zone_id) AS volume,
          ARRAY(SELECT yield FROM ref_pivot ORDER BY zone_id) AS yield) AS allocations,
      ARRAY(SELECT strategy FROM ref_empty ORDER BY strategy) AS empty
   FROM peak_slot AS pk CROSS JOIN params AS p2) AS reference,
  (SELECT AS STRUCT
      ARRAY(SELECT FORMAT_DATE('%F', week_start) FROM weeks ORDER BY week_index) AS weeks,
      ARRAY(SELECT n FROM n_stops ORDER BY n) AS n_values,
      ARRAY(SELECT AS STRUCT
          a.n, a.strategy, a.capture_mean, a.capture_min, a.capture_max, a.fare_mean,
          a.delta_capture_mean, a.delta_fare_mean, a.delta_fare_min, a.delta_fare_max,
          a.weeks_better, a.weeks_worse, a.weeks_tied
        FROM bt_agg AS a
        ORDER BY a.n, a.strategy) AS `rows`) AS backtest,
  'Completed pickups only; no unserved demand, supply, cost or profit; weights ignore saturation and the backtest assumes capacity; a modelled simulation, not a recommendation.' AS limits
)) AS payload
FROM verify AS v
CROSS JOIN params AS p
WHERE v.bad = 0
