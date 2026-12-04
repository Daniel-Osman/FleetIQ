# Plan - M-02a: storage admission, gold marts, model docs

**EXECUTING UNDER DANIEL'S AUTHORIZATION, 2026-11-26 (D33) - never plan-approved.** Roadmap
`tasks/plan-m02.md`; slice 1 of 3. Revision 3 is terminal and was not resubmitted. The plan gate is
still `blocked` - no CLEAR at either tier - and Daniel directed execution anyway: a named bypass,
recorded in `docs/decisions.md`, not waived and not deleted. The milestone is not signed as if the
review had passed. Ceiling raised to 400 GiB for this cycle by `FLEETIQ_MTD_CEILING_GIB=400` (D33);
the 250 default returns when it is unset.

## Facts

- Source `silver.yellow_trips_clean`, 272,085,511 rows, microsecond-exact (D27). Its `service_date`
  and `pickup_dayofweek` (`EXTRACT(DAYOFWEEK)`, 1 = Sunday) are reused; no mart re-derives a date.
- Silver accepts on a UTC window, so a pickup at `2018-01-01 00:30+00` has service date
  **2017-12-31** in New York. The expected date set comes from silver, never from a hard-coded range.
- `taxi_zone_geom`: 263 rows, **260 distinct `zone_id`**. `zone_dim` proves attributes identical per
  id before it selects with `ANY_VALUE`; a conflicting dimension row fails the build.
- Cost: one full pass measured **18,330 MiB** (`recompute_foundation.sql`); a gold mart is one pass
  over the same view - an estimate, not a measurement (D11).
- Storage: spec bound **8 GiB owned**, free tier **10 GiB**. Rechecked 2026-11-26 (D32): measured
  owned **176.93 MiB** (`bench.classification` 185,525,995 B, `bench.rule_fixture` 1,684 B,
  `gold.reject_summary` 401 B, `gold.build_facts` 42 B; four views report 0). Gold marts modelled
  at <= 475,020 rows (`zone_daily`) x 100 B = **<= 0.05 GiB**, so M-02a lands near **0.22 GiB**
  against the 8 GiB bound. M-02b's 5.87 GiB copy takes the total to about **6.1 GiB**, under both.
  Ceiling 250 GiB, no override without Daniel.

## Mart contracts - the spec, no invented names

`gold.exec_daily`, one row per `service_date`, partitioned by it: `service_date` | `trips INT64` |
`gross_fare NUMERIC` | `gross_total NUMERIC` | `avg_fare NUMERIC` | `avg_distance_mi NUMERIC` |
`avg_duration_min NUMERIC`, plus `distance_sum`/`duration_sum` because a coarser grain divides sums,
not means (`SPEC-executive-command-center.md:16-29`). Pinned: `avg_fare = ROUND(gross_fare/trips, 2)`,
`avg_distance_mi = ROUND(distance_sum/trips, 3)` (miles), `avg_duration_min =
ROUND(duration_sum/60000000/trips, 2)` (microseconds to minutes).

`gold.zone_daily`, one row per `(service_date, zone_id)`, partitioned `service_date`, clustered
`zone_id`: `service_date` | `zone_id` | `zone_name` | `borough` | `trips` | `gross_fare` |
`centroid_lat FLOAT64` | `centroid_lng FLOAT64`. No `GEOGRAPHY`: the report ships centroid lat/long
and a polygon stays a connector question (`SPEC-geographic-demand-intelligence.md:16-42`).

`gold.zone_hour_profile`, **sparse** rows per `(zone_id, day_of_week, hour_of_day)`, <= 43,680,
unpartitioned: `zone_id` | `zone_name` | `borough` | `day_of_week INT64` | `hour_of_day INT64` |
`trips` | `gross_fare`. No zero-filled grid, and no test may demand one.

`gold.zone_dim`, 260 rows: `zone_id` | `zone_name` | `borough` | `centroid_lat` | `centroid_lng`.
The join key M-02c inherits; no consumer outside M-02a yet.

## Phase 0 - admission (no CTAS, no query)

| # | Step | Files | Acceptance |
|---|---|---|---|
| P1 | Metadata-only preflight: `bq show --format=json` for **every** table in the four datasets (an inventory miss is a refusal), `numBytes` (logical, never called physical), typed parse, per-mart estimate, replacement and scratch headroom; plus offline `-SelfTest` on parses, thresholds and a broken response | `scripts/preflight.ps1` | refuses on missing, non-numeric or unknown output, and on any dataset whose table list cannot be read; refuses if owned + estimate + replacement + scratch + 0.5 GiB > **8 GiB**; the 10 GiB sandbox test is retired by D29, and overage above the free tier is billable, so the cost estimate needs recheck; runs on **every** CTAS path - fresh, resume and `-Phase all` - not once per month; every self-test case prints `OK` |

**Hold:** releases on two facts only - Daniel's written authorization for M-02, and the guard's
`INFORMATION_SCHEMA` month-to-date read, the wrapper's only accepted budget source. Unknown headroom
is a refusal. No query runs first, not even the guard's own.
## Phase 1 - marts (only after P1 passes)

| # | Step | Files | Acceptance |
|---|---|---|---|
| M1 | `zone_dim` first among CTAS jobs: prove attributes identical per id, then select | `sql/gold/gold_zone_dim.sql` | 260 rows; two-way `EXCEPT DISTINCT` against `SELECT DISTINCT zone_id FROM taxi_zone_geom` empty both ways; fail on any id with >1 (name, borough, centroid) |
| M2 | `exec_daily` | `sql/gold/gold_exec_daily.sql` | dates unique; spans exactly what silver spans, `2017-12-31` included if present |
| M3 | `zone_daily` | `sql/gold/gold_zone_daily.sql` | key unique; `bq show --format=json` names partition `service_date` and cluster `zone_id` |
| M4 | `zone_hour_profile` | `sql/gold/gold_zone_hour_profile.sql` | <= 43,680 rows; key unique; day 1-7, hour 0-23 in range; no invented zero rows |
| M5 | Independent oracle: **one** submission reads silver once (`GROUPING SETS`) and compares both `(service_date, trips, gross_fare)` and `(service_date, zone_id, trips, gross_fare)` two-way - marts can agree with each other and both be wrong | `sql/tests/test_gold_oracle.sql` | zero rows; cap 25 GiB, one pass, budgeted below |
| M6 | Grain, keys, completeness, reconciliation on named tuples, including `zone_hour_profile` vs `zone_daily` per `zone_id` on `(trips, gross_fare)`; an empty profile fails, it cannot pass quietly | `sql/tests/test_gold_grain_zone_daily.sql`, `sql/tests/test_gold_grain_zone_hour.sql`, `sql/tests/test_gold_reconcile_exec_zone.sql`, `sql/tests/test_gold_reconcile_zone_hour.sql`, `sql/tests/test_gold_keys.sql` | zero rows each; 8 + 6 = **14 tests** |
| M7 | Injection: drop key `(2021-03-02, 132)` from a `bench.tmp_zone_daily` copy; both real assertions must return rows with counts, and `COUNT(*)` must prove exactly one key left; `DROP TABLE` in `finally`, absence proved even when an assertion fails | `sql/tests/inject/inject_gold_drop_zone.sql`, `scripts/gate.ps1` | gate prints the failing test and its count; `-Inject gold-drop-zone` exit 1; unknown `-Inject` refuses |
| M8 | Docs, evals, evidence, record: dictionary two-way against `bq show --schema`; 4 evals under `sql/evals/`; gate output quoted; digests re-frozen over 5 scripts + SQL tree | `docs/model/erd.md`, `docs/model/dictionary.md`, `evals/cases.psd1`, `evals/manifest.psd1`, `scripts/gate.ps1`, `NOW.md`, `HISTORY.md`, `tasks/todo.md` | `tests 14/14 evals 21/21 - PASS`; M-02a entry in `tasks/todo.md` |

## Gate semantics

One global declared set; `-Phase` selects nothing about tests or evals, and this slice adds no phase
filtering (that would weaken D24/D25). M-02a adds 6 tests and 4 evals, so acceptance is the full run.
`-Phase all` pays silver (60 GiB cap, 18,694 MiB measured) **and** gold (~92 GiB). Resume: a CTAS is
atomic per table, so a refusal at M3 leaves M1-M2 landed and nothing partial; the run records what
landed and restarts at the failed step. No DML, no half table.

| Run | Scan | Cap reserved |
|---|---|---|
| 4 CTAS builds, `zone_dim` first | ~18.3 GiB each, ~73 GiB | 25 GiB each |
| Oracle (one pass), tests, evals: ~40 submissions | ~19 GiB scan | 4 GiB: 100 MiB guard cap each |
| **M-02a total** | **~92 GiB estimate**, plus retries | - |
## Acceptance

```powershell
./scripts/preflight.ps1 -SelfTest
./scripts/preflight.ps1                 # metadata only; bytes or refusal
./scripts/build.ps1 -Phase gold         # exit 0; row counts + owned bytes
./scripts/gate.ps1                      # exit 0; the one global set
```

Expected: `zone_dim 260 OK`, `exec_daily <n> days OK`, `zone_daily <n> rows OK`,
`zone_hour_profile <= 43680 rows OK`, `oracle OK`, `grain zone_daily OK`,
`reconcile per date OK`, `storage owned < 8 GiB OK`, `tests 14/14 evals 21/21`.
**Out of scope:** benchmark and its copy (M-02b), Data Studio specs and canvas (M-02c), forecasting,
any change to the reject rules, any rebuild of silver, any commit or publish.
