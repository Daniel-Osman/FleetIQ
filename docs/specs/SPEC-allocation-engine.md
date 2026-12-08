status: revision 2, 2026-12-07 - the one allowed revision after `plan-reviewer-sol` returned REVISE with 7 findings. No query has run and no number here is newly measured. No PASS is claimed.
plan: `tasks/plan-m04-m05.md` Arc B (M-05)
decisions: D37, D42, D44, D45 (2 GiB ceiling), D46 (one authorized gate), D47 (sparse profile)

# SPEC - allocation-engine

## Objective

Answer the source's M5 deliverable - "Build the allocation simulator, backtest recommendations,
and publish an executive decision report" (`docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md`
§7 M5) and dashboard 04's decision - "Which allocation scenario performs best under stated
assumptions?" (§4) - with one deterministic allocation rule over `gold.zone_hour_profile` and
`gold.zone_daily`, three strategies, exact integer apportionment, a week-ahead backtest against the
proportional-to-last-week-volume baseline, and the page producer contract Arc C consumes.

Success = one reader can run the named calls, see every allocation sum exactly to `N` for every
`N` in the proved range, see the backtest replay scored against its baseline, and read what those
numbers cannot mean. Nothing here is a recommendation: the output is a modelled simulation, and the
backtest score is a measurement of that simulation on history, not of the business.

The page section itself is Arc C (plan: "page edits land serially in one pass at C"). This spec ships
the engine, the JSON and the written reading; it does not touch `site/index.html`, and nothing in it
makes a rendered section a condition of M-05.

## Source data and the allocation unit

### The two marts

Both are measured readbacks in `docs/model/dictionary.md`, not estimates:

| Mart | Grain | Rows | Bytes | Date | Fields this spec uses |
|---|---|---|---|---|---|
| `gold.zone_hour_profile` | `(zone_id, day_of_week, hour_of_day)` | 42,173 (ceiling 43,680) | 3,022,639 | none - whole history | `zone_id`, `zone_name`, `borough`, `day_of_week` (1 = Sunday), `hour_of_day` (0-23), `trips`, `gross_fare` |
| `gold.zone_daily` | `(service_date, zone_id)` | 402,813 | 32,001,965 | partitioned by `service_date`, clustered by `zone_id` | `service_date`, `zone_id`, `trips`, `gross_fare` |

`trips` is `COUNT(*)` of accepted silver rows in both marts; `gross_fare` is `SUM(fare_amount)`,
metered fare in USD, `NUMERIC(38,9)`. Per `zone_id`, the sums of `trips` and `gross_fare` over all
rows are equal between the two marts (dictionary, "Re-aggregation") - the one join the marts support,
because they share no finer key.

### The unit

**One allocation unit is one zone inside one scope. The simulator's scope is one
`(day_of_week, hour_of_day)` slot; the backtest's scope is one Monday-Sunday week.**

Why this unit, from the data:

- `zone_hour_profile` is the only mart with a within-week time shape, so the interactive allocation
  can only be hour-of-week x zone. Its grain is exactly `(zone, slot)`.
- `zone_daily` is the only mart with a date, so a week-ahead backtest can only be daily/weekly x zone.
  The profile cannot join a date, and using it in the backtest would leak the scored weeks into the
  weights (it averages 2017-2022, including W). The backtest therefore reads `zone_daily` only.
- A zone is the operational unit: it has a name, a borough and a centroid. A borough would hide the
  distribution the fleet slider exists to show.

For slot `s = (dow, hour)` and zone `z`, with rows only where observed:

```
d_z = zone_hour_profile.trips        for (z, s)
r_z = zone_hour_profile.gross_fare   for (z, s)
D   = SUM_z d_z                     over the slot
R   = SUM_z r_z                     over the slot
```

For week `W` and zone `z`:

```
d_W,z = SUM(zone_daily.trips)      over service_date in W
r_W,z = SUM(zone_daily.gross_fare) over service_date in W
```

**Sparse is not zero.** The profile has 42,173 of 43,680 possible cells (1,507 absent, 3.45%). An
absent `(z, s)` means no accepted pickup was ever observed there - not that demand was zero. Every
formula below gives an absent cell weight 0, which is the only defensible choice (inventing a row is
worse), and the limitation is repeated on the page: allocations cannot go to a zone the data never
saw in that slot.

## B1 - the rule and the three strategies

### Weights, by formula

Each strategy is a non-negative weight vector `w` over the zones of one unit. Only the ratios matter;
the apportionment receives the raw weights.

| Strategy | Weight `w_z` | Equivalent share form | What it optimises | What it deliberately ignores |
|---|---|---|---|---|
| `volume` | `d_z` | `d_z / D` | trips served, under the assumption that a zone serves in proportion to its vehicles | fare per trip; that a zone can saturate |
| `yield` | `r_z` | `r_z / R` | gross metered fare, under the same proportional assumption | trip volume as a goal; saturation - a high-fare, low-volume zone receives more vehicles than it can use |
| `balanced` | `d_z * R + r_z * D` | `(d_z/D + r_z/R) / 2` | neither, deliberately: the arithmetic mean of the two shares | both equally; it has no measured exchange rate between a trip and a dollar |

`balanced` is the mean of the two shares because `d_z*R + r_z*D = D*R*(d_z/D + r_z/R)`, and dividing
every weight by the common factor `D*R` changes no quota. It is not a compromise tuned to a result;
it is the plain average of the only two shares the mart supports.

Degenerate cases, all explicit, none a division by zero:

- `D = 0` (a slot with no rows): no allocation for any strategy; the page shows the empty state.
- `R = 0` with `D > 0`: `yield` has every weight 0 (`W = 0`) and allocates nothing - it is marked
  `empty`, and its sum check is `SUM(alloc) = 0`, never `= N`; `balanced` falls back to `volume`
  (the volume share is the only defined share); `volume` is unaffected.
- A zone with `d_z > 0, r_z = 0`: `yield` gives it weight 0 and no vehicles. That is a stated
  consequence of "prioritise fare", not a bug.

Every strategy ignores the same things: zone saturation in the weights, repositioning distance and
cost (the centroids exist but there is no travel time), driver supply, traffic, elasticity, and any
demand not observed in the mart. Saturation is only in the backtest's score, below.

### OR-Tools is not used in this arc

`docs/product/source/Google OR-Tools.md` proposes CP-SAT for a constrained assignment (fleet
capacity, minimum coverage, zone caps, repositioning cost, fairness). That is a Python solver
service - a stack change this repo does not have and this arc does not make. This spec solves the
unconstrained proportional assignment by apportionment in SQL. The constrained problem is named out
of scope; if Daniel wants it, it needs its own decision, runtime and spend.

## Integer and deterministic apportionment

### The rule: largest remainder, exact rationals

Given an integer `N >= 1`, zones `Z`, and weights `w_z >= 0` not all zero, with `W = SUM_z w_z`:

1. Quota, exact rational: `q_z = N * w_z / W`.
2. Base: `b_z = FLOOR(q_z)` - the integer part.
3. Seats left: `S = N - SUM_z b_z`.
4. Remainder numerator: `m_z = N * w_z - b_z * W` - the fractional part of `q_z` over the common
   denominator `W`; comparing `m_z` compares the fractions exactly, with no decimal rounding.
5. Order zones by `(m_z DESC, zone_id ASC)` and give one extra seat to the first `S`.
6. `alloc_z = b_z + extra_z`.

The implementation uses `NUMERIC` (exact decimal) arithmetic with `DIV`/`MOD` on integers after the
scale check below, so step 4 is an integer comparison, never a float comparison.

### Arithmetic bound and zero denominators

BigQuery `NUMERIC` has 38 digits of precision and 9 decimal places, so at most **29 integer
digits**: its maximum is below `1e29`. (`BIGNUMERIC` is wider, 76 digits with 38 decimal places, but
is not needed here.) The extract validates, before any `DIV`/`MOD`:

```
max_n * MAX(W) < 1e29        -- W = SUM(weight) over one unit and strategy
```

At the mart's scale `W` for `balanced` is `2 * D * R` per slot, order `1e14` (D order `1e6` trips,
R order `1e7` dollars), so the product is order `1e18` - 11 orders inside the bound. The check is what
decides; it is never assumed. A unit and strategy with `W = 0` takes the empty branch: no quota, no
`DIV`, no `MOD`, an all-zero vector marked `empty`. A check failure or a non-finite value emits no
payload at all.

### The tie-break

**`zone_id` ascending, compared as STRING in byte order** (so `'10'` precedes `'2'`). The zone
dictionary is sorted in the same order, so the page's zone index order is the tie-break order. There
is no second key: two zones with equal remainder are decided by the id alone, and the order is a
total order because `zone_id` is unique in both marts.

### Worked examples (frozen as fixtures)

| Weights | N | Quotas | Bases | Remainders | Seats | Allocation |
|---|---|---|---|---|---|---|
| zones a,b,c = 5,3,2 | 7 | 3.5, 2.1, 1.4 | 3,2,1 | .5, .1, .4 | 1 | 4,2,1 - the .5 takes the seat |
| zones a,b,c = 1,1,1 | 4 | 1.333, 1.333, 1.333 | 1,1,1 | equal | 1 | 2,1,1 - the seat goes to the smallest id |
| zones a,b = 1,1 | 1 | 0.5, 0.5 | 0,0 | equal | 1 | 1,0 - smallest id |
| zones a,b,c = 1000,1,1 | 10 | 9.98, 0.01, 0.01 | 9,0,0 | .98, .01, .01 | 1 | 10,0,0 |

The second and third rows are tie cases; the first and fourth are unequal-remainder cases, which the
tie-order mutation cannot prove and a separate assertion must.

### Proof that the sum is exactly `N` for every `N` in 1..10,000

For any `N` and any weights:

- `SUM q_z = N` exactly, so `S = N - SUM b_z = SUM (q_z - b_z) = SUM frac(q_z)`, a non-negative
  integer by construction (`b_z <= q_z`).
- Each `frac(q_z) < 1` and `frac(q_z) = 0` exactly when `m_z = 0`, so `S <= COUNT(m_z > 0)`; when
  `S > 0` the inequality is strict, because `S` is a sum of `COUNT(m_z > 0)` terms each strictly
  below 1. There are therefore always at least `S` zones with a non-zero remainder to take the extra
  seats, and none of them has weight 0 (`w_z = 0` implies `q_z = 0`, `b_z = 0`, `m_z = 0`).
- Therefore `SUM alloc_z = SUM b_z + S = N`, `alloc_z >= 0`, and a zero-weight zone is never
  allocated.

No assumption about `N` is used, so the argument holds for every `N`; `N = 1..10,000` is the range
the test enumerates (the slider stops at 1,000; 10,000 is 10x the UI maximum and is `max_n`).

## B2 - the allocation SQL

### What it writes: one JSON extract, no table

`sql/exports/allocation_extract.sql` returns **one row, one column** (`payload`, a JSON string).
The caller turns it into `site/data/allocation.json`. No new table is created: the 42,173 profile
cells would truncate as rows at the client's row limit (D44: `bq` prints at most `--max_rows`, now
10,000), and as one JSON cell they cannot.

**Capture procedure - three outcomes that are never conflated.**

1. Run the wrapper. A non-zero exit is a **query error**: stop, write nothing, record the job id and
   the unreadable bill as unreadable (D37), never as zero.
2. The wrapper prints CSV. Parse it with a CSV reader (`ConvertFrom-Csv`), never a comma split: the
   one JSON field contains commas and doubled quotes.
3. **Zero data rows** (a header alone is this case, not a payload): the extract's `verify` block
   refused. Stop; do not write; the empty output is the failure signal and is quoted in the ledger.
4. More than one data row, or more than one field: contract violation. Stop.
5. Exactly one row and one field: parse it as JSON (`ConvertFrom-Json`) as a validation - it must be
   an object with the B4 keys. The parse does not rewrite the text.
6. Measure the field's UTF-8 byte length. `> 2,097,152` (2 MiB): stop.
7. Write the field text byte-for-byte as UTF-8 **without BOM** to `site/data/allocation.json`.

**How the file is tied to the producing job.** The run-log row for this call carries the job id,
`bytes_billed`, `cap_bytes` and the stamped `sha256` of the submitted SQL body. Two hashes are
recorded beside that job id and are never substituted for each other:

- `sql_sha256` - the stamped hash of the SQL body, trailing whitespace trimmed; this is what the
  marker and the run-log column carry, and it proves which query ran;
- `payload_sha256` - SHA-256 of `site/data/allocation.json` as written; this is what proves the file
  came from that run's output.

Both go in `docs/costs/allocation.md` and the ledger row, with the job id.

### Inputs

`gold.zone_hour_profile` (all 42,173 rows), `gold.zone_daily` (only `service_date, zone_id, trips,
gross_fare`, only the 119 days 2022-08-01..2022-11-27: the 9 weeks used for scoring W and W-1, plus 56
days so the D42 partial-day rule can be recomputed for every scored day from its own eight prior
same-weekday observations - the earliest day, 2022-09-26, needs 2022-08-01 as its `d-56`), and
`gold.zone_dim` (260 rows, 12,454 B: the page dictionary and the `zone_index` order). Nothing else:
no model, no `INFORMATION_SCHEMA` read.

### Query shape

```
extract
|-- profile     zone_hour_profile, every row, ordered (day_of_week, hour_of_day, zone_id)
|-- zones       zone_dim, 260 rows, ordered zone_id (STRING) - the dictionary and zone_index order
|-- peak_slot   (day_of_week, hour_of_day) with the largest SUM(trips);
|               ties by (day_of_week, hour_of_day) ascending
|-- reference   peak_slot, N = 200, the apportionment of each strategy
|-- weekly      zone_daily over 2022-08-01..2022-11-27, one textual reference, tagged by
|               (week index 1..8, role W or W-1), aggregated per (week, role, zone)
|-- partial     the D42 rule over the same read: trips(d) < 0.10 * median(trips(d-7k), k=1..8)
|-- backtest    per (week, strategy, N stop): allocate N over W-1's zones,
|               LEFT JOIN W's demand, score (formulas below)
|-- backtest_agg  per (strategy, N): means, min/max, sign counts
|-- verify      every check below; bad = 0 required
`-- SELECT TO_JSON_STRING(STRUCT(...)) FROM verify WHERE bad = 0
```

The apportionment is one row per `(week, strategy, N, zone)` from a `UNION ALL` of the three weight
columns, then `base = DIV(N*w, W)`, `rem = MOD(N*w, W)`,

```
SUM(base) OVER (PARTITION BY week, strategy, N)              -- the seats total, per target week
ROW_NUMBER() OVER (PARTITION BY week, strategy, N
                   ORDER BY rem DESC, zone_id ASC)           -- the rank, per target week
alloc = base + IF(rank <= N - SUM(base) OVER (PARTITION BY week, strategy, N), 1, 0)
```

The week partition is explicit: the same zone appears once per week and a rank that ignored the week
would mix eight weeks of remainders.

`weekly` is the only textual reference to `zone_daily`, and `profile` the only one to
`zone_hour_profile`; the caps below are sized on inlined references, because CTE reuse is not a
guarantee (see §Spend envelope).

### `verify` - the extract emits nothing unless all of these hold

1. `zones` is `zone_dim`: 260 rows, 260 distinct ids. No zone in the profile lies outside it, and
   every zone in the 119-day `zone_daily` read appears in the profile. A zone absent from the
   profile is unobserved (zone 103), not an error, so neither check is set equality.
2. The exported slot arrays each have the profile's own row count (counted from the mart, never a
   constant), and zipping them on `(day_of_week, hour_of_day, zone_index)` reproduces the profile's `trips` and `gross_fare` exactly.
3. Every zone appears at most once per slot; `day_of_week` in 1..7; `hour_of_day` in 0..23.
4. For each reference strategy: if `W > 0`, the vector sums to 200, has no vehicle on a zero weight,
   and equals the rule recomputed on the same rows; if `W = 0`, every entry is 0 and the strategy is
   marked `empty`.
5. The backtest week starts are exactly the 8 frozen below, every W and W-1 day is present, and no
   day in the scoring window is a partial day by the D42 rule (recomputed from the 119-day read).
6. For every `(week, N, strategy)` with `W > 0`: `SUM(alloc) = N` over W-1's zones even where W has no
   row; for `W = 0`: `SUM(alloc) = 0` and `empty`. For every `(week, N)`: `0 <= served <= demand`
   as integers and `demand` equals W's row-only total.
7. `capture_volume - capture_baseline = 0` exactly, on the integer served totals, for every
   `(week, N)`.
8. `max_n * MAX(W) < 1e29`.

A failure yields an empty result - the failure signal - and the arc stops.

### Size admission: the bound, not an estimate

The file is bounded by field maxima, not guessed:

| Part | Bound | Arithmetic |
|---|---|---|
| `slots`, five parallel arrays x 42,173 entries | 1,855,612 B | per cell across the five arrays: dow 1 + hour 2 + zone_index 3 + trips 9 (272,085,511 is 9 digits, a cell is at most the total) + fare 24 (max FLOAT64 JSON text) + 5 commas = 44; 42,173 x 44 |
| `zones` (260 objects, zone_id <= 3, name <= 40, borough <= 15) | 20,800 B | 260 x 80 |
| `reference` (3 x 260 integers) | 3,120 B | 780 x 4 |
| `backtest` (126 rows, 13 fields) | 20,160 B | 126 x 160 |
| meta, keys, braces | 2,000 B | - |
| **Bound** | **1,901,692 B** | vs the **2,097,152 B** budget |

The capture procedure enforces the budget on the measured file (step 6); the bound above says it can
hold. No BigQuery table is created, so no owned-storage admission applies: the file is 0.01% of the
8 GiB bound and of the 10 GiB free tier. Model bytes: none. If a later pass wants a materialised
allocation table instead, that is a new storage estimate and Daniel's decision, not this spec.

## B3 - the backtest

### Weeks

Eight consecutive Monday-Sunday weeks, all fully inside the series and clear of every partial day
the D42 sweep flagged (2022-09-18 and 2022-12-01):

| # | Week W | Previous week W-1 |
|---|---|---|
| 1 | 2022-10-03..2022-10-09 | 2022-09-26..2022-10-02 |
| 2 | 2022-10-10..2022-10-16 | 2022-10-03..2022-10-09 |
| 3 | 2022-10-17..2022-10-23 | 2022-10-10..2022-10-16 |
| 4 | 2022-10-24..2022-10-30 | 2022-10-17..2022-10-23 |
| 5 | 2022-10-31..2022-11-06 | 2022-10-24..2022-10-30 |
| 6 | 2022-11-07..2022-11-13 | 2022-10-31..2022-11-06 |
| 7 | 2022-11-14..2022-11-20 | 2022-11-07..2022-11-13 |
| 8 | 2022-11-21..2022-11-27 | 2022-11-14..2022-11-20 |

The window is this spec's choice, frozen here; moving it is a spec change. It is not the forecast
holdout and shares no claim with it - there is no model in this path.

### The demand-response model and the score

The allocation is in vehicles; demand is in trips. The bridge is a stated assumption:

```
c = 100 trips per vehicle per week
```

A vehicle serves at most `c` completed pickups in a week, and a zone cannot serve more than its
demand. `c` is a modelling assumption, not measured from anything in the repo (the source itself
says vehicle inventories are absent and would have to be synthetic). It is a named constant in the
extract; changing it is a spec change.

Zone universes are explicit, because they are the difference between a correct score and one that
flatters itself:

```
Z_alloc = zones with a row in W-1        -- the allocation universe, also the sum-to-N universe
Z_W     = zones with a row in W          -- the demand universe
demand_W = SUM over z in Z_W of d_W,z    -- independent of any allocation
```

For week `W`, fleet `N`, strategy `s`, `v_{s,W,z}` = apportionment of `N` over W-1's weights:

```
served_{s,W,z} = LEAST( COALESCE(d_W,z, 0), c * v_{s,W,z} )   for z in Z_alloc  (LEFT JOIN W)
served_{s,W}   = SUM over z in Z_alloc of served_{s,W,z}
capture_{s,W}  = served_{s,W} / demand_W
y_W,z          = SAFE_DIVIDE(r_W,z, d_W,z)                    -- NULL when d_W,z = 0
served_fare_{s,W} = SUM over z of served_{s,W,z} * COALESCE(y_W,z, 0)
```

`capture` is served-trips capture: the fraction of W's completed pickups the allocation could have
served. `served_fare` is **imputed**, not realized: it is W's zone mean fare applied to the served
trips, not the fare those trips actually collected. Both are computed for every strategy and for the
baseline.

**The denominator case the reviewer named, frozen as a fixture.** W demand is 200, of which 100 is
in a W-only zone with no allocation and 100 is served by the allocation. `served = 100`,
`demand_W = 200`, `capture = 0.5` - never `100/100 = 1.0`. An inner join from allocation to W would
return exactly that 1.0; the LEFT JOIN plus the independent denominator is what prevents it.

### Baseline and comparison

The baseline is **proportional to last week's volume**: `v_base = apportion(N, d_{W-1})`, computed in its own CTE from its own expression, not aliased to the volume strategy, and scored with the same formulas. It equals `volume` mathematically, and that equality is the wiring control: the two vectors must be equal every week, and `served_volume - served_baseline` must be exactly 0 as an integer, every week and every `N`. A swap in either CTE breaks it.

The strategies compared against it are `balanced` and `yield`:

```
delta_capture = capture_s - capture_base
delta_fare    = served_fare_s - served_fare_base
```

**Sign counts are exact and capture-only.** `weeks_better` / `weeks_worse` / `weeks_tied` count weeks by
the sign of the integer `served_s - served_base` - not of the divided ratio, and not of the fare.
Fare has no sign counts: it is an imputed float, so its mean, min and max deltas are reported and
nothing is counted from it. The ranges (`capture_min`, `capture_max`, `delta_fare_min`,
`delta_fare_max`) are emitted per `(N, strategy)` in the JSON's backtest rows.

`N` stops are the page's slider stops 50..1,000 step 25 (39 values) plus 2,500, 5,000 and 10,000 - 42
values, so the page's backtest line is exact at every slider position. Eight weeks is too few for a
confidence interval: the range and the sign counts are reported, and nothing is called significant.

### What the backtest measures, and what it cannot

It measures, on a replay of eight historical weeks under the stated capacity model, how much of each
week's **observed** pickup volume each rule would have captured, and the imputed fare attached to it.

It cannot: see unserved demand (refused requests, unmet hails are not in the data); show that the
allocation caused a trip; measure profit, savings or cost (no operating costs exist; `gross_fare` is
metered fare, not revenue); price repositioning (no travel time); resolve by hour (daily grain); or
generalise past `c`, `N` and those eight weeks. A strategy's rank can change with `c` and `N`; that
dependence is reported, not hidden. No savings claim is made anywhere.

## B4 - the page producer contract (Arc C consumes, Arc B produces)

`site/data/allocation.json`, one object, produced by the extract. Every value is a native BigQuery
JSON type: **BigQuery has no `ARRAY<ARRAY>`**, so the large block is columnar arrays of primitives
and the small blocks are arrays of structs, never tuple arrays.

| Field | Type | Meaning |
|---|---|---|
| `source` | string | the two mart names |
| `is_modelled` | bool | `true` - every allocation is a simulation |
| `unit` | string | `"vehicles per zone in one (day_of_week, hour_of_day) slot"` |
| `apportionment` | string | `"largest remainder over exact rational quotas; ties by zone_id ascending (STRING)"` |
| `max_n` | int | `10000` - the proved maximum |
| `strategies` | array of string | `["balanced","volume","yield"]` |
| `capacity_trips_per_vehicle_week` | int | `100` - the backtest assumption |
| `backtest_baseline` | string | `"proportional to W-1 trips (the volume strategy)"` |
| `backtest_fare_basis` | string | `"served trips x W's zone mean fare - imputed, not realized"` |
| `zones` | array of struct `{zone_id, zone_name, borough}` | 260 rows, `zone_id` ascending (STRING order); the array index is `zone_index` |
| `slots.day_of_week` | array of int | 42,173 entries, 1 = Sunday |
| `slots.hour_of_day` | array of int | 42,173 entries, 0-23 |
| `slots.zone_index` | array of int | 42,173 entries, index into `zones` |
| `slots.trips` | array of int | 42,173 entries |
| `slots.gross_fare` | array of float | 42,173 entries; display precision only, the SQL keeps `NUMERIC` |
| `reference.slot` | array of int | `[day_of_week, hour_of_day]` of the peak slot |
| `reference.n` | int | `200` |
| `reference.allocations` | struct of three arrays of int | 260 entries each, in `zones` order - the SQL answer the page must reproduce |
| `backtest.weeks` | array of string | the 8 week starts |
| `backtest.n_values` | array of int | the 42 stops |
| `backtest.rows` | array of struct | per `(n, strategy)`: `n, strategy, capture_mean, capture_min, capture_max, fare_mean, delta_capture_mean, delta_fare_mean, delta_fare_min, delta_fare_max, weeks_better, weeks_worse, weeks_tied` |
| `limits` | string | `"Completed pickups only; no unserved demand, supply, cost or profit; weights ignore saturation and the backtest assumes capacity; a modelled simulation, not a recommendation."` |

The five `slots` arrays are parallel: each is `ARRAY(SELECT expr FROM profile ORDER BY day_of_week,
hour_of_day, zone_id)` from the same CTE, so alignment is structural, and `verify` 2 re-checks it
against the profile.

Arc C's page section must then (this is the consumer's acceptance, not M-05's):

- label `day_of_week` as `1 = Sunday`, render a slot selector over the 168 slots, default the peak slot;
- offer the three strategies, default `balanced`;
- offer the fleet slider 50..1,000 step 25, default 200, never more than `max_n`;
- recompute the weights and the apportionment in JS from `slots`, and reproduce `reference.allocations`
  exactly at the reference slot and `N = 200` - a page test asserts it;
- render zones sorted by allocated vehicles descending then `zone_id` ascending, top 10 plus one
  "Other zones (k)" row whose count is the sum of the rest, so the footer always reads `N / N`;
- show the backtest row for the slider's exact stop, with `N`, `c`, the baseline and the fare basis named;
- carry a visible "modelled simulation" label and the limits sentence;
- show an empty state, not a division, for a slot with no rows or a strategy with no weight.

The JS apportionment is display: every number the spec publishes is produced by SQL. A near-tie
(two zones' remainders differing by less than float precision) is the one place the JS could differ
from SQL; the reference check covers the exported case, and the page never claims a number the SQL
did not compute.

## B5 - the written reading the page carries

> This panel splits a simulated fleet of N vehicles across pickup zones for one hour of the week,
> under three rules: **volume** follows each zone's share of completed pickups, **yield** follows its
> share of metered fares, and **balanced** averages the two shares. The bars are a model of where a
> fleet would sit under each rule, not a recommendation - the weights are the 2017-2022 average
> shape of completed pickups, they give no zone a capacity, and a zone the data never saw in this
> hour receives nothing. The backtest replays eight weeks of autumn 2022: each rule allocates from
> the previous week's zone totals and is scored against the next week's completed pickups, under
> 100 trips per vehicle per week. It measures only how much of the observed pickup volume a rule
> would have captured, and an estimate of the fare attached to it - the fare of served trips valued
> at each zone's average, not fares actually collected. It cannot see demand that went unserved, so
> it cannot show that a rule earned more money - nothing here is a savings or profit claim.

## Testing strategy

Tests are SQL returning the offending rows; empty = pass. All three are added to
`evals/manifest.psd1`, or the gate fails an unlisted file.

| File | Returns rows when |
|---|---|
| `sql/tests/test_allocation_apportionment.sql` | over four fixture vectors - 260 distinct weights, 260 equal weights, 3 positive of 260, 2 equal - and every `N` in 1..10,000: `SUM(alloc) != N`; an allocation is negative; a zero-weight zone receives a vehicle; or the tie-break order is violated. It asserts all four worked examples by name (the unequal-remainder ones separately, because the tie mutation proves only the tie assertion) and, as a liveness check, that a deliberately mutated remainder order *does* produce a violation - a test that cannot fail is not a test |
| `sql/tests/test_allocation_marts.sql` | per zone, the profile's `SUM(trips)` or `SUM(gross_fare)` differs from `zone_daily`'s; a mart's distinct zone set differs from `zone_dim`'s; the profile row count differs from 42,173; a backtest day is missing or is a D42 partial day (recomputed from the 119-day read, not imported from the frozen sweep); the 8 week starts differ from the frozen table |
| `sql/tests/test_allocation_backtest.sql` | a known-answer weekly fixture (inline rows, hand-computed): a W-only zone, a W-1-only zone, and W actuals changed between two runs that must leave W's allocation identical; the baseline vector differs from the volume vector; the exact integer served and demand totals differ from their hand values (compared before any division, so aggregation order cannot drift them); the 100-served / 100-W-only case gives capture 0.5; for any real week and `N`: `SUM(alloc) != N`, `served > demand`, or the volume control differs from the baseline by anything but exactly 0 |

New eval case in `evals/cases.psd1` (26 -> 27), a separate scalar file in both the case list and
`evals/manifest.psd1`:

| Case | File | Expected | Why it is frozen |
|---|---|---|---|
| `gold_zone_hour_profile_rows` | `gold_zone_hour_profile_rows.sql` | 42173 | the profile's measured row count (`docs/model/dictionary.md`); the mart is sparse by construction, so a dropped or duplicated cell changes it. M-02a froze the other three marts, not this one |

The backtest's capture and fare figures are **not** frozen as eval cases: they are output of a
scoring model with an assumed `c`, and freezing them would push the next person to edit the case when
`c` or the window changes. They are recorded with their job id in `docs/costs/allocation.md`, and the
extract checks the control against the recorded constants it emits.

**Negative proof.** A copy of the extract with one reference allocation moved by one vehicle (and
kept non-negative) is run once: it must return **zero rows**, because its `verify` block recomputes
the reference and counts the mismatch. The copy lives under `sql/_rendered/`, is excluded from the
manifest digest (D25), and is deleted after the run; its job id and empty output are quoted in the
ledger. This proves the extract can fail, not only pass.

## Acceptance criteria

1. `site/data/allocation.json` is one JSON cell from one capped job, captured by the procedure above:
   260 zones; the five slot arrays each 42,173 long and zipping to `gold.zone_hour_profile` with
   equal `trips` and `gross_fare`; every reference vector sums to 200 (or is all-zero and `empty` when
   its weight is 0) and equals the rule recomputed; `max_n` = 10,000, and the apportionment test is
   green for `N` = 1..10,000 over four vectors; the file is at most 2,097,152 B.
2. The backtest holds exactly the 8 weeks above, each W-1 complete and no D42 partial day; `demand_W`
   is W's row-only total for every week; the volume control delta is exactly 0 at every `(week, N)`;
   the JSON figures equal `docs/costs/allocation.md` and carry the job id and both hashes.
3. Every wrapper invocation in §Spend envelope - 6 calls, payload and guard - is capped, worst case
   1,132,462,080 B (1,080 MiB), under D45's 2 GiB, with the pre-submission check applied before each
   call; each job stays inside its own cap.
4. `docs/costs/allocation.md` carries the strategy table, the backtest table by `N` and strategy
   with the ranges, the week window, the `c` assumption, the served-fare imputation, the job ids,
   both hashes and the limitations.
5. `./scripts/gate.ps1` (one run, authorized by D46) ends green, `tests 22/22 evals 27/27`, exit 0,
   new tests and case discovered both ways. If the gate fails, M-05 is not PASS and the arc reports;
   a second gate run is Daniel's call.
6. The producer contract is met: every B4 field is present and validated, and the written reading is
   in the report. Rendering the section in `site/index.html` is Arc C's acceptance, not M-05's.

## Spend envelope

D45 sets Arc B's ceiling at **2 GiB = 2,147,483,648 B**. The six-call envelope below is the plan; the
extra GiB is rerun headroom, not a plan to spend it. Each call is charged the guard's own 100 MiB cap
(104,857,600 B), not an observed average. A wrapper call runs one guard query and then one payload job.

| # | Wrapper invocation | Count | Payload cap each | Payload worst case | Guard worst case |
|---|---|---|---|---|---|
| 1 | `allocation_extract.sql` (B2 + B3, the JSON) | 1 | 100,663,296 | 100,663,296 | 104,857,600 |
| 2 | `test_allocation_apportionment.sql` | 1 | 33,554,432 | 33,554,432 | 104,857,600 |
| 3 | `test_allocation_marts.sql` | 1 | 100,663,296 | 100,663,296 | 104,857,600 |
| 4 | `test_allocation_backtest.sql` | 1 | 134,217,728 | 134,217,728 | 104,857,600 |
| 5 | `gold_zone_hour_profile_rows.sql` (the eval) | 1 | 33,554,432 | 33,554,432 | 104,857,600 |
| 6 | negative extract (mutated reference, must return 0 rows) | 1 | 100,663,296 | 100,663,296 | 104,857,600 |
| | **Total** | **6** | | **503,316,480 B** | **629,145,600 B** |

**The sum, in bytes.** 503,316,480 B payload + 629,145,600 B guard = **1,132,462,080 B = 1,080 MiB**.
In integer MiB: `6 x 100 + (96 + 32 + 96 + 128 + 32 + 96) = 600 + 480 = 1,080 MiB`. D45's ceiling is
2,147,483,648 B; headroom is **1,015,021,568 B = 968 MiB**. The revision raised three caps by 32 MiB
each (marts, backtest, negative) over the 984 MiB plan D45 records, to cover the worst-case scan
counts stated next; caps are ceilings, not expected billing.

**Scan assumptions behind each cap.** A shared CTE is not proof of one scan: the planner may inline
it per reference, so each cap is sized on a stated worst-case reference count, and the file's textual reference count to each base table is recorded in the ledger when the SQL is written.

| Call | Base-table bytes | Worst-case inlined scans | Required B | Cap |
|---|---|---|---|---|
| extract | profile 3,022,639; zone_daily 32,001,965; zone_dim 12,454 | profile 2, zone_daily 2 | 70,061,662 | 100,663,296 (96 MiB) |
| marts test | profile + zone_daily + zone_dim 12,454 | profile 2, zone_daily 2 | 70,061,662 | 100,663,296 (96 MiB) |
| backtest test | zone_daily | 3 | 96,005,895 | 134,217,728 (128 MiB) |
| negative extract | same as extract | same as extract | 70,049,208 | 100,663,296 (96 MiB) |
| apportionment test | none (inline fixtures) | 0 | 0 | 33,554,432 (32 MiB) |
| eval | profile 3,022,639 | 1 | 3,022,639 | 33,554,432 (32 MiB) |

The negative-extract row is the reviewer's finding: 67,108,864 B was below the 70,061,662 B two full
mart reads plus the dimension need, so it is raised rather than justified by CTE reuse.

**Pre-submission check, before every invocation.** Read `spent` as the sum of `bytes_billed` for
this arc's jobs from `docs/costs/run-log.csv`, guard rows included. Read `next` as
`104,857,600 + the cap of the job about to run`. Submit only if

```
spent + next <= 2,147,483,648
```

- first call (extract): `0 + 104,857,600 + 100,663,296 = 205,520,896 B` (196 MiB) -> pass;
- last call in the worst case: `1,132,462,080 - (100,663,296 + 104,857,600) = 926,941,184` before,
  `+ 205,520,896 = 1,132,462,080 B` -> pass, 968 MiB left;
- a missing or unparseable `bytes_billed` makes `spend` unknown; unknown is the ceiling, so the
  submission is refused (D37: unreadable is not zero).

A seventh wrapper call now fits under D45 (smallest: 138,412,032 B, total 1,270,874,112 B), but
adding one is still Daniel's decision - the six calls are the plan.

A guard refusal stops the arc and is reported; a cap is never raised to get past it.

### The full gate (D46: authorized once) - caps and failure branches, separately from expected billing

One run of `./scripts/gate.ps1` with no flags is authorized for M-05's PASS. Its exposure is not the
six-call envelope and is stated separately:

- **Caps it requests** (`scripts/gate.ps1:585-598,615`): `test_gold_oracle.sql` **25 GiB**; each of the other **21** tests **2 GiB**; each of the **27** eval cases **2 GiB**; every wrapper call also runs its **100 MiB** guard query. `-Recompute` is not part of this authorization (it would add a 30 GiB capped pass).
- **Failure branches**: a test whose wrapped count is non-zero is re-run raw at the same cap (`gate.ps1:605`) - a diagnostic rerun that can double that test's bill; a query error is charged its cap and counted as a failure; the gate keeps going and exits 1; the arc then stops.
- **Cap exposure, one clean pass**: `25 + 21x2 + 27x2 = 121 GiB` payload, plus `49 x 100 MiB = 4.8 GiB` of guard queries = **125.8 GiB**.
- **Cap exposure with every test failing once**: `+ 25 + 21x2 = 67 GiB` of diagnostic reruns = **192.8 GiB**. Against the 250 GiB project guard and 45.14 GiB month-to-date, that worst case would consume most of the remaining 204.9 GiB; the guard is the backstop and can refuse mid-run.
- **Expected billing**: the oracle is expected to cache-hit at 0 B (D46: no tables created since M-04, same SQL); the gold tests and evals each read at most ~35 MB; D46 records ~0.9 GiB expected for guard rows. Expected is roughly 1-3 GiB, and the 18,344 MiB oracle bill happened when it was not cached.

The caps are not an expected spend; the exposure is what the caps allow.

## Files this arc writes

```
sql/exports/allocation_extract.sql
sql/tests/test_allocation_apportionment.sql
sql/tests/test_allocation_marts.sql
sql/tests/test_allocation_backtest.sql
sql/evals/gold_zone_hour_profile_rows.sql
site/data/allocation.json            (new, from the extract)
evals/cases.psd1                     (+1 case, existing values untouched)
evals/manifest.psd1                  (+3 tests, +1 eval)
docs/costs/allocation.md             (new: figures, job ids, hashes, window, limitations)
docs/costs/run-log.csv               (the wrapper's rows; evidence, appended not retyped)
tasks/todo.md                        (ledger rows, quoted output)
```

Transient, not in the tree: `sql/_rendered/allocation_extract_negative.sql` (the negative copy,
deleted after its run).

## Boundaries

- **Always**: cap every query; one statement per file; label every allocation modelled and the
  backtest a replay; record the job id and both hashes for every published number; stop on unreadable
  spend.
- **Ask first**: a seventh wrapper call; any ceiling above D45's 2 GiB; a second gate run; a different
  yield formula, capacity `c`, `N` stops or week window.
- **Never**: put W's actuals into W's allocation; call a vehicle count a measured optimum; claim
  savings, profit or a causal effect; call imputed fare realized fare; tune a strategy after reading
  the backtest; edit a frozen case value; allocate a vehicle to a zone with no observed weight; widen
  a test to turn it green.

## Limitations the report and the page must state

- Completed pickups are not total demand: no refused request, no idle vehicle, no driver, no cost.
- The profile is the 2017-2022 average shape, pandemic included; it is not the current week's shape.
- Sparse: an absent zone-slot is unobserved, not zero, and receives no vehicles.
- The weights ignore saturation; the backtest's capacity `c = 100` is an assumption, and the rank
  can depend on it and on `N`.
- `served_fare` is imputed - W's zone mean fare applied to served trips - not realized fare.
- The backtest is a replay, not an experiment: allocation does not cause demand, and 8 weeks is not
  a sample.
- `gross_fare` is metered fare only - no tips, tolls, taxes or operating cost - so "yield" is fare,
  never profit.
- Zones 264/265 are dropped at silver, so the outer-borough fringe is understated.
- The page's JS apportionment is display; a near-tie below float precision could differ from SQL,
  caught only at the exported reference.

## Out of scope

Named so nothing is dropped silently:

- OR-Tools / CP-SAT, Python, Cloud Run, or any solver service - the intake's constrained assignment
  (`docs/product/source/Google OR-Tools.md` §3) is a different problem and a stack change.
- Minimum-coverage, zone caps, fairness constraints, repositioning cost, vehicle routing.
- Hour-level backtesting (needs silver, not a mart).
- Real supply, unserved demand, elasticity, weather.
- A new gold table; the page edit (`site/index.html`) and its sections - Arc C; publishing; commit.

## Decisions this spec needs from Daniel

1. **The yield formula.** This spec proposes `w = gross_fare` (fare-share). A fare-per-trip weight
   (`w = gross_fare / trips`) is a different strategy with a different distribution. Open.
2. **The capacity constant and `N` stops.** `c = 100` trips/vehicle/week and the 42 stops are
   assumptions; a different `c` changes the capture figures. Open.
3. **The page slot selector.** All 168 slots (~0.9 MB inlined in Arc C) versus one fixed slot
   (small). This spec proposes all 168. Open.
4. **A seventh wrapper call.** It now fits under D45, but the six calls are the plan; adding one is
   still a decision. Open.

D46 answers the full-gate question for one run; a second run is Daniel's.

## Review record

**Plan gate round 1, 2026-12-07 - `plan-reviewer-sol` (GPT-6.2 Sol, standing in for the tier):
REVISE, 7 findings (1-4 High, 5-7 Medium).** This is the one allowed revision. Every finding is
addressed below; no finding is disputed outright, and the two places where the reviewer offered a
choice record the choice and its reason.

| # | Finding | Resolution |
|---|---|---|
| 1 | weekly score not demand-complete | §B3 now names `Z_W` and `Z_alloc`: `demand_W = SUM over Z_W` is computed independently of the allocation; served is a LEFT JOIN over `Z_alloc` (COALESCE to 0), so W-1 allocations stay in the sum-to-N universe and a W-only zone contributes to the denominator only; the quota total and rank are partitioned by `(week, strategy, N)`; the 100-served / 100-W-only case is a frozen fixture expecting 0.5 |
| 2 | NUMERIC bound wrong | §Apportionment states NUMERIC's 29 integer digits, bounds `max_n * MAX(W) < 1e29`, validates before `DIV`/`MOD`, gives the `W = 0` empty branch, and the proof now says `S <= COUNT(m_z > 0)`, strict only when `S > 0`. All sum checks are conditional on `W > 0`; a zero-fare `yield` is all-zero and `empty`, never a failed `= N`. Chose NUMERIC with the 1e29 bound over the BIGNUMERIC alternative: the product is order 1e18, NUMERIC is already exact, and BIGNUMERIC's function support is less uniform - no gain for 11 orders of margin |
| 3 | extract and admission | §B2 says BigQuery has no `ARRAY<ARRAY>`, so the contract is columnar primitive arrays for `slots` and structs for `zones`, `reference` and `backtest` (B4); the capture procedure is parse CSV -> exactly one row and one field -> JSON validity -> UTF-8 size <= 2,097,152 -> write, with query error, zero rows and header-only kept as distinct outcomes; `sql_sha256` (stamped body hash) and `payload_sha256` (file hash) are recorded together with the job id; the estimate is replaced by a field-maxima bound of 1,901,692 B against the 2,097,152 B budget |
| 4 | spend exposure | §Spend envelope keeps the six calls and now reports the D46 gate separately: 25 GiB oracle + 21x2 GiB tests + 27x2 GiB evals + 49x100 MiB guards = 125.8 GiB one pass, + 67 GiB diagnostic reruns = 192.8 GiB cap exposure, against expected 1-3 GiB. The negative-extract cap is raised 64 -> 96 MiB because 64 MiB is below the 70,049,208 B of two full mart reads, and every cap now has its scan assumption in a table |
| 5 | D42 dependency | Chosen: account for the extra read. The extract and the marts test read `zone_daily` from 2022-08-01, so the D42 rule is recomputed locally for every scored day from its own eight prior weeks; the frozen sweep output is not imported |
| 6 | tests | §Testing adds the known-answer weekly fixture (W-only zone, W-1-only zone, changed W actuals leaving W's allocation identical), the baseline as its own CTE separate from the volume strategy, exact integer served/demand comparisons before division, and states that the tie-order mutation proves only the tie assertion - the unequal-remainder examples have their own assertions |
| 7 | reporting boundary | §B3 states `served_fare` is imputed (W's zone mean on served trips); sign counts are defined on the integer `served` delta, capture only, and fare ranges are emitted in `backtest.rows`; acceptance 6 is now producer-side only - the rendered section is Arc C's acceptance, never M-05's |

No PASS is claimed. The next gate reads this revision.
