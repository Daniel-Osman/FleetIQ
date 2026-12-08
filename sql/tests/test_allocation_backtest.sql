-- test: the allocation backtest - its zone universes, its demand denominator, its control, and a
-- known-answer fixture.
-- Returns the offending rows; empty = pass.
--
-- FIXTURE (inline rows, hand-computed). capacity c = 100 trips per vehicle per week, N = 4.
-- W-1: A d=100, B d=50, C d=10 (W = 160). Quotas: A 2.5, B 1.25, C 0.25; bases 2/1/0, one seat
-- left, A's remainder .5 takes it -> alloc A=3, B=1, C=0. W: A d=60, B d=80, D d=100 (D is W-only).
-- served = LEAST(d_W, c*alloc): A 60, B 80, C 0 -> 140. demand_W = 240 (W's own total, D included).
-- The baseline is the same rule over W-1 trips, so its served total must equal volume's 140.
-- Re-running with different W actuals must leave the W-1 allocation identical: the allocation
-- never reads W.
--
-- SECOND FIXTURE (the denominator case the plan reviewer named): W demand is 200 - 100 in a W-only
-- zone with no allocation, 100 served. capture must be 0.5, never 100/100 = 1.0. An inner join
-- from the allocation to W returns exactly 1.0, so this fixture fails on that wiring.
--
-- REAL WEEKS: for every frozen week, strategy and N stop, SUM(alloc) over W-1's zones must equal
-- N, served must stay within [0, demand], and the volume strategy's integer served total must
-- equal the baseline's exactly - they are the same rule computed twice, and a swap in either CTE
-- breaks the equality. The baseline vector must also equal the volume vector zone by zone.
WITH
-- ============================================================================================
-- Known-answer fixture
-- ============================================================================================
fx_params AS (
  SELECT CAST(100 AS INT64) AS capacity, CAST(4 AS INT64) AS n
),
fx_rows AS (
  SELECT 'W-1' AS role, 'A' AS zone_id, CAST(100 AS INT64) AS d, CAST(500 AS NUMERIC) AS r
  UNION ALL SELECT 'W-1', 'B', 50, 100
  UNION ALL SELECT 'W-1', 'C', 10, 50
  UNION ALL SELECT 'W', 'A', 60, 300
  UNION ALL SELECT 'W', 'B', 80, 160
  UNION ALL SELECT 'W', 'D', 100, 400
),
fx_w1 AS (SELECT zone_id, d, r FROM fx_rows WHERE role = 'W-1'),
fx_w AS (SELECT zone_id, d, r FROM fx_rows WHERE role = 'W'),
fx_quota AS (
  SELECT zone_id, d,
    DIV(p.n * d, SUM(d) OVER ()) AS base,
    MOD(p.n * d, SUM(d) OVER ()) AS rem,
    p.n
  FROM fx_w1 CROSS JOIN fx_params AS p
),
fx_ranked AS (
  SELECT *, SUM(base) OVER () AS base_total, ROW_NUMBER() OVER (ORDER BY rem DESC, zone_id) AS rnk
  FROM fx_quota
),
fx_allocated AS (
  SELECT zone_id, base + IF(rnk <= n - base_total, 1, 0) AS alloc
  FROM fx_ranked
),
fx_scored AS (
  SELECT a.zone_id, a.alloc,
    LEAST(COALESCE(w.d, 0), p.capacity * a.alloc) AS served
  FROM fx_allocated AS a
  CROSS JOIN fx_params AS p
  LEFT JOIN fx_w AS w USING (zone_id)
),
fx_demand AS (SELECT SUM(d) AS demand FROM fx_w),
fx_totals AS (SELECT SUM(served) AS served FROM fx_scored),
-- Different W actuals: the allocation vector is recomputed beside each and must not move.
fx_w_changed AS (SELECT zone_id, d + 1000 AS d, r * 2 AS r FROM fx_w),
fx_alloc_a AS (
  SELECT a.zone_id, a.alloc FROM fx_allocated AS a JOIN fx_w AS w USING (zone_id)
),
fx_alloc_b AS (
  SELECT a.zone_id, a.alloc FROM fx_allocated AS a JOIN fx_w_changed AS w USING (zone_id)
),
fx_alloc_moved AS (
  SELECT zone_id, alloc FROM fx_alloc_a
  EXCEPT DISTINCT
  SELECT zone_id, alloc FROM fx_alloc_b
),
fx_expected AS (
  SELECT 'A' AS zone_id, CAST(3 AS INT64) AS alloc UNION ALL SELECT 'B', 1 UNION ALL SELECT 'C', 0
),
fx_alloc_wrong AS (
  SELECT zone_id, alloc FROM fx_allocated
  EXCEPT DISTINCT
  SELECT zone_id, alloc FROM fx_expected
),
-- 100 served by the allocation, 100 in a W-only zone: capture 0.5, never 1.0.
fx2_rows AS (
  SELECT 'W-1' AS role, 'A' AS zone_id, CAST(100 AS INT64) AS d
  UNION ALL SELECT 'W', 'A', 100
  UNION ALL SELECT 'W', 'D', 100
),
fx2_alloc AS (
  SELECT zone_id, DIV(d, SUM(d) OVER ()) AS alloc
  FROM fx2_rows WHERE role = 'W-1'
),
fx2_served AS (
  SELECT SUM(LEAST(COALESCE(w.d, 0), CAST(100 AS INT64) * a.alloc)) AS served
  FROM fx2_alloc AS a LEFT JOIN (SELECT zone_id, d FROM fx2_rows WHERE role = 'W') AS w USING (zone_id)
),
fx2_demand AS (SELECT SUM(d) AS demand FROM fx2_rows WHERE role = 'W'),
fx2_capture AS (
  SELECT SAFE_DIVIDE(served, demand) AS capture FROM fx2_served CROSS JOIN fx2_demand
),

-- ============================================================================================
-- The real frozen weeks
-- ============================================================================================
params AS (
  SELECT CAST(100 AS INT64) AS capacity, CAST(10000 AS INT64) AS max_n,
    CAST('99999999999999999999999999999.999999999' AS NUMERIC) AS numeric_bound
),
block_roles AS (
  SELECT b AS block, b AS week_index, 'W' AS role FROM UNNEST(GENERATE_ARRAY(1, 8)) AS b
  UNION ALL
  SELECT b, b + 1, 'W-1' FROM UNNEST(GENERATE_ARRAY(0, 7)) AS b
),
daily AS (
  SELECT service_date, zone_id, trips, gross_fare
  FROM `fleetiq-analytics-2026.gold.zone_daily`
  WHERE service_date BETWEEN DATE '2022-08-01' AND DATE '2022-11-27'
),
week_agg AS (
  SELECT DIV(DATE_DIFF(service_date, DATE '2022-09-26', DAY), 7) AS block,
    zone_id, SUM(trips) AS d, SUM(gross_fare) AS r
  FROM daily
  WHERE service_date >= DATE '2022-09-26'
  GROUP BY block, zone_id
),
week_role AS (
  SELECT br.week_index, br.role, wa.zone_id, wa.d, wa.r,
    SUM(wa.d) OVER (PARTITION BY br.week_index, br.role) AS d_total,
    SUM(wa.r) OVER (PARTITION BY br.week_index, br.role) AS r_total,
    SUM(IF(br.role = 'W', wa.d, 0)) OVER (PARTITION BY br.week_index) AS demand_w
  FROM week_agg AS wa
  JOIN block_roles AS br ON br.block = wa.block
),
weekly_zone AS (
  SELECT week_index, zone_id,
    SUM(IF(role = 'W-1', d, 0)) AS d_w1,
    SUM(IF(role = 'W-1', r, 0)) AS r_w1,
    MAX(IF(role = 'W-1', d_total, NULL)) AS w1_d_total,
    MAX(IF(role = 'W-1', r_total, NULL)) AS w1_r_total,
    SUM(IF(role = 'W', d, 0)) AS d_w,
    SUM(IF(role = 'W', r, 0)) AS r_w,
    MAX(IF(role = 'W-1', 1, 0)) AS in_w1,
    MAX(demand_w) AS demand_w
  FROM week_role
  GROUP BY week_index, zone_id
),
n_stops AS (
  SELECT n FROM UNNEST(GENERATE_ARRAY(50, 1000, 25)) AS n
  UNION ALL SELECT 2500 UNION ALL SELECT 5000 UNION ALL SELECT 10000
),
strategy_weights AS (
  SELECT s.strategy, z.week_index, z.zone_id, z.d_w, z.r_w,
    SAFE_DIVIDE(z.r_w, z.d_w) AS y_w, z.demand_w,
    CASE s.strategy
      WHEN 'volume' THEN CAST(z.d_w1 AS NUMERIC)
      WHEN 'yield' THEN z.r_w1
      ELSE IF(z.w1_r_total = 0, CAST(z.d_w1 AS NUMERIC), z.d_w1 * z.w1_r_total + z.r_w1 * z.w1_d_total)
    END AS w
  FROM weekly_zone AS z
  CROSS JOIN (SELECT strategy FROM UNNEST(['balanced', 'volume', 'yield']) AS strategy) AS s
  WHERE z.in_w1 = 1
),
base_weights AS (
  SELECT 'baseline' AS strategy, week_index, zone_id, d_w, r_w,
    SAFE_DIVIDE(r_w, d_w) AS y_w, demand_w, CAST(d_w1 AS NUMERIC) AS w
  FROM weekly_zone
  WHERE in_w1 = 1
),
weight_union AS (
  SELECT * FROM strategy_weights
  UNION ALL
  SELECT * FROM base_weights
),
weighted AS (
  SELECT *, SUM(w) OVER (PARTITION BY week_index, strategy) AS w_total
  FROM weight_union
),
bt_input AS (
  SELECT w.week_index, w.strategy, s.n, w.zone_id, w.w, w.w_total, w.d_w, w.y_w, w.demand_w, p.capacity
  FROM weighted AS w
  CROSS JOIN n_stops AS s
  CROSS JOIN params AS p
  WHERE w.strategy != 'baseline' AND w.w_total * p.max_n < p.numeric_bound
),
bt_quota AS (
  SELECT *, DIV(n * w, IF(w_total = 0, 1, w_total)) AS base, MOD(n * w, IF(w_total = 0, 1, w_total)) AS rem
  FROM bt_input
),
bt_ranked AS (
  SELECT *,
    SUM(base) OVER (PARTITION BY week_index, strategy, n) AS base_total,
    ROW_NUMBER() OVER (PARTITION BY week_index, strategy, n ORDER BY rem DESC, zone_id) AS rnk
  FROM bt_quota
),
bt_alloc AS (
  SELECT week_index, strategy, n, zone_id, w_total, d_w, y_w, demand_w, capacity,
    IF(w_total = 0, 0, base + IF(rnk <= n - base_total, 1, 0)) AS alloc
  FROM bt_ranked
),
bt_served AS (
  SELECT week_index, strategy, n,
    CAST(SUM(LEAST(COALESCE(d_w, 0), capacity * alloc)) AS INT64) AS served,
    MAX(demand_w) AS demand
  FROM bt_alloc
  GROUP BY week_index, strategy, n
),
base_quota AS (
  SELECT b.week_index, s.n, b.zone_id, b.d_w, p.capacity, b.w_total,
    DIV(s.n * b.w, IF(b.w_total = 0, 1, b.w_total)) AS base,
    MOD(s.n * b.w, IF(b.w_total = 0, 1, b.w_total)) AS rem
  FROM weighted AS b
  CROSS JOIN n_stops AS s
  CROSS JOIN params AS p
  WHERE b.strategy = 'baseline' AND b.w_total * p.max_n < p.numeric_bound
),
base_ranked AS (
  SELECT *,
    SUM(base) OVER (PARTITION BY week_index, n) AS base_total,
    ROW_NUMBER() OVER (PARTITION BY week_index, n ORDER BY rem DESC, zone_id) AS rnk
  FROM base_quota
),
base_alloc AS (
  SELECT week_index, n, zone_id, d_w, capacity,
    IF(w_total = 0, 0, base + IF(rnk <= n - base_total, 1, 0)) AS alloc
  FROM base_ranked
),
base_served AS (
  SELECT week_index, n,
    CAST(SUM(LEAST(COALESCE(d_w, 0), capacity * alloc)) AS INT64) AS served_base
  FROM base_alloc
  GROUP BY week_index, n
),
-- The baseline vector and the volume vector are the same rule computed twice: they must agree
-- zone by zone, not only in their served totals.
bt_vector_diff AS (
  SELECT week_index, n, zone_id, alloc FROM bt_alloc WHERE strategy = 'volume'
  EXCEPT DISTINCT
  SELECT week_index, n, zone_id, alloc FROM base_alloc
),
bt_sum_check AS (
  SELECT week_index, strategy, n, SUM(alloc) AS total, ANY_VALUE(w_total) AS w_total
  FROM bt_alloc
  GROUP BY week_index, strategy, n
)
SELECT 'fx_alloc' AS problem,
  CONCAT(zone_id, ' alloc=', CAST(alloc AS STRING), ' expected from the hand computation')
FROM fx_alloc_wrong
UNION ALL
SELECT 'fx_served', CONCAT('served=', CAST(served AS STRING), ' hand value 140')
FROM fx_totals
WHERE served != 140
UNION ALL
SELECT 'fx_demand', CONCAT('demand=', CAST(demand AS STRING), ' hand value 240')
FROM fx_demand
WHERE demand != 240
UNION ALL
SELECT 'fx_w_actuals_moved_the_allocation', zone_id
FROM fx_alloc_moved
UNION ALL
SELECT 'fx_capture', CONCAT('capture=', CAST(capture AS STRING), ' expected 0.5 (never 1.0)')
FROM fx2_capture
WHERE capture IS NULL OR ABS(capture - 0.5) > 0.0000001
UNION ALL
SELECT 'bt_sum', CONCAT(CAST(week_index AS STRING), ' ', strategy, ' n=', CAST(n AS STRING),
  ' total=', CAST(total AS STRING))
FROM bt_sum_check
WHERE total != IF(w_total = 0, 0, n)
UNION ALL
SELECT 'bt_bounds', CONCAT(CAST(week_index AS STRING), ' ', strategy, ' n=', CAST(n AS STRING),
  ' served=', CAST(served AS STRING), ' demand=', CAST(demand AS STRING))
FROM bt_served
WHERE served < 0 OR served > demand
UNION ALL
SELECT 'bt_control', CONCAT(CAST(v.week_index AS STRING), ' n=', CAST(v.n AS STRING),
  ' volume=', CAST(v.served AS STRING), ' baseline=', CAST(b.served_base AS STRING))
FROM bt_served AS v
JOIN base_served AS b USING (week_index, n)
WHERE v.strategy = 'volume' AND v.served != b.served_base
UNION ALL
SELECT 'bt_baseline_vector', CONCAT(CAST(week_index AS STRING), ' n=', CAST(n AS STRING), ' zone=', zone_id)
FROM bt_vector_diff;
