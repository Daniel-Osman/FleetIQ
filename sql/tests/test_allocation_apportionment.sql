-- test: the apportionment rule, exhaustively over four fixture vectors and every N in 1..10,000.
-- Returns the offending rows; empty = pass. The rule under test is the spec's:
--   q = N*w/W, base = FLOOR(q), seats = N - SUM(base), extra to the top seats by
--   (remainder DESC, zone_id ASC as STRING).
-- The four vectors are 260 distinct weights, 260 equal weights, 3 positive of 260 and 2 equal -
-- the last two are the degenerate shapes (most zones carry no weight; two zones tie exactly).
-- For every (vector, N) it asserts: SUM(alloc) = N; no allocation is negative; no zero-weight zone
-- receives a vehicle; and the tie order is not violated, where a violation means a non-extra zone
-- with a larger remainder than an extra zone, or an equal remainder and a smaller zone id.
-- It also asserts the four worked examples of the spec by name - the unequal-remainder ones
-- (unequal_5_3_2_n7, unequal_1000_1_1_n10) as well as the ties, because the mutation below proves
-- only the tie assertion - and, as a liveness check, that a deliberately reversed remainder order
-- DOES produce a violation: a test that cannot fail is not a test.
WITH
n_values AS (
  SELECT n FROM UNNEST(GENERATE_ARRAY(1, 10000)) AS n
),
vectors AS (
  SELECT 'distinct' AS vector, LPAD(CAST(z AS STRING), 3, '0') AS zone_id, CAST(z AS NUMERIC) AS w
  FROM UNNEST(GENERATE_ARRAY(1, 260)) AS z
  UNION ALL
  SELECT 'equal', LPAD(CAST(z AS STRING), 3, '0'), CAST(1 AS NUMERIC)
  FROM UNNEST(GENERATE_ARRAY(1, 260)) AS z
  UNION ALL
  SELECT 'three_positive', LPAD(CAST(z AS STRING), 3, '0'),
    IF(z = 1, CAST(50 AS NUMERIC), IF(z = 2, CAST(30 AS NUMERIC), IF(z = 3, CAST(20 AS NUMERIC), CAST(0 AS NUMERIC))))
  FROM UNNEST(GENERATE_ARRAY(1, 260)) AS z
  UNION ALL
  SELECT 'two_equal', LPAD(CAST(z AS STRING), 3, '0'), IF(z <= 2, CAST(1 AS NUMERIC), CAST(0 AS NUMERIC))
  FROM UNNEST(GENERATE_ARRAY(1, 260)) AS z
),
vector_w AS (
  SELECT vector, SUM(w) AS W FROM vectors GROUP BY vector
),
apportioned AS (
  SELECT v.vector, nv.n, v.zone_id, v.w, vw.W AS w_total,
    DIV(nv.n * v.w, vw.W) AS base,
    MOD(nv.n * v.w, vw.W) AS rem
  FROM vectors AS v
  JOIN vector_w AS vw USING (vector)
  CROSS JOIN n_values AS nv
  WHERE vw.W > 0
),
ranked AS (
  SELECT *,
    SUM(base) OVER (PARTITION BY vector, n) AS base_total,
    ROW_NUMBER() OVER (PARTITION BY vector, n ORDER BY rem DESC, zone_id) AS rnk
  FROM apportioned
),
allocated AS (
  SELECT *, base + IF(rnk <= n - base_total, 1, 0) AS alloc
  FROM ranked
),
summed AS (
  SELECT vector, n, SUM(alloc) AS total FROM allocated GROUP BY vector, n
),
-- Two layers: the extremes over extras and non-extras, then the counts that use them.
order_extremes AS (
  SELECT vector, n, zone_id, rem, base, alloc,
    MIN(IF(alloc > base, rem, NULL)) OVER (PARTITION BY vector, n) AS min_rem_extra
  FROM allocated
),
order_check AS (
  SELECT vector, n,
    COUNTIF(alloc = base AND rem > min_rem_extra) AS rem_violations,
    MIN(IF(alloc = base AND rem = min_rem_extra, zone_id, NULL)) AS min_nonextra_id,
    MAX(IF(alloc > base AND rem = min_rem_extra, zone_id, NULL)) AS max_extra_id
  FROM order_extremes
  GROUP BY vector, n
),

-- The four worked examples of the spec, frozen as fixtures by name.
examples AS (
  SELECT 'unequal_5_3_2_n7' AS name, 'a' AS zone_id, CAST(5 AS NUMERIC) AS w,
    CAST(7 AS INT64) AS n, CAST(4 AS INT64) AS expected
  UNION ALL SELECT 'unequal_5_3_2_n7', 'b', 3, 7, 2
  UNION ALL SELECT 'unequal_5_3_2_n7', 'c', 2, 7, 1
  UNION ALL SELECT 'tie_1_1_1_n4', 'a', 1, 4, 2
  UNION ALL SELECT 'tie_1_1_1_n4', 'b', 1, 4, 1
  UNION ALL SELECT 'tie_1_1_1_n4', 'c', 1, 4, 1
  UNION ALL SELECT 'tie_1_1_n1', 'a', 1, 1, 1
  UNION ALL SELECT 'tie_1_1_n1', 'b', 1, 1, 0
  UNION ALL SELECT 'unequal_1000_1_1_n10', 'a', 1000, 10, 10
  UNION ALL SELECT 'unequal_1000_1_1_n10', 'b', 1, 10, 0
  UNION ALL SELECT 'unequal_1000_1_1_n10', 'c', 1, 10, 0
),
example_w AS (
  SELECT name, n, SUM(w) AS W FROM examples GROUP BY name, n
),
example_quota AS (
  SELECT e.name, e.zone_id, e.n, e.expected,
    DIV(e.n * e.w, ew.W) AS base,
    MOD(e.n * e.w, ew.W) AS rem
  FROM examples AS e
  JOIN example_w AS ew USING (name, n)
),
example_ranked AS (
  SELECT *,
    SUM(base) OVER (PARTITION BY name) AS base_total,
    ROW_NUMBER() OVER (PARTITION BY name ORDER BY rem DESC, zone_id) AS rnk
  FROM example_quota
),
example_result AS (
  SELECT name, zone_id, expected, base + IF(rnk <= n - base_total, 1, 0) AS alloc
  FROM example_ranked
),

-- Liveness: the same tie vector at N = 4, with the remainder order deliberately reversed. The
-- assertion above must fire on it; an assertion that stayed quiet would prove nothing.
mutation AS (
  SELECT zone_id, base, rem,
    SUM(base) OVER () AS base_total,
    ROW_NUMBER() OVER (ORDER BY rem ASC, zone_id DESC) AS rnk
  FROM apportioned
  WHERE vector = 'equal' AND n = 4
),
mutation_alloc AS (
  SELECT *, base + IF(rnk <= 4 - base_total, 1, 0) AS alloc
  FROM mutation
),
mutation_check AS (
  SELECT
    MIN(IF(alloc = base, zone_id, NULL)) AS min_nonextra,
    MAX(IF(alloc > base, zone_id, NULL)) AS max_extra
  FROM mutation_alloc
)
SELECT 'sum' AS problem,
  CONCAT(vector, ' n=', CAST(n AS STRING), ' total=', CAST(total AS STRING))
FROM summed
WHERE total != n
UNION ALL
SELECT 'negative', CONCAT(vector, ' n=', CAST(n AS STRING), ' zone=', zone_id)
FROM allocated
WHERE alloc < 0
UNION ALL
SELECT 'zero_weight_allocated', CONCAT(vector, ' n=', CAST(n AS STRING), ' zone=', zone_id)
FROM allocated
WHERE w = 0 AND alloc > 0
UNION ALL
SELECT 'tie_order', CONCAT(vector, ' n=', CAST(n AS STRING),
  ' rem_violations=', CAST(rem_violations AS STRING),
  ' min_nonextra=', COALESCE(min_nonextra_id, '-'),
  ' max_extra=', COALESCE(max_extra_id, '-'))
FROM order_check
WHERE rem_violations > 0 OR min_nonextra_id < max_extra_id
UNION ALL
SELECT 'worked_example', CONCAT(name, ' zone=', zone_id, ' expected=', CAST(expected AS STRING),
  ' got=', CAST(alloc AS STRING))
FROM example_result
WHERE alloc != expected
UNION ALL
SELECT 'mutation_not_caught', 'equal weights, N=4, remainder order reversed'
FROM mutation_check
WHERE min_nonextra IS NULL OR max_extra IS NULL OR min_nonextra >= max_extra;
