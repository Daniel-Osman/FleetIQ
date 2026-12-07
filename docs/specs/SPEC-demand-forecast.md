status: revision 3a, 2026-12-06 - two mechanical fixes from the round-3 plan-reviewer-sol response: the spend envelope now counts every wrapper call at the guard's 100 MiB cap, and A2/A4 provenance predicates are total. Daniel accepts the recorded findings and authorizes the build without a CLEAR (D39). Revision 3b (records pass, 2026-12-07) adds D43 (extract row 7 raised to 67,108,864 B; envelope 4,039,114,752 B) and D44 (the `--max_rows` truncation fix), and rewrites §Provenance to match the scoring guard CTEs on disk.
plan: `tasks/plan-m04-m05.md` Arc A (M-04)

# SPEC - demand-forecast

## Objective

Answer the source's M4 deliverable - "forecast dashboard, accuracy results, and model
limitations" (`docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md` §7 M4) and
its §6 row "Predictive analytics - forecast accuracy against a simple baseline" - by forecasting
daily accepted trip volume with BigQuery ML and reporting its error against a seasonal-naive
baseline on a holdout window frozen before the model is trained.

Success = one reader can run the named commands, see the holdout error of the model next to the
baseline's, see a forward forecast marked modelled, and read what the number cannot mean.

Daniel authorized BigQuery ML for this arc on 2026-12-06 in `tasks/plan-m04-m05.md`, which also
sets the arc estimate at "under 1 GiB". Revision 3a shows that bound cannot hold every wrapper call
at the guard's own 100 MiB cap and proposes 4 GiB (§Spend envelope, D39). `SPEC-data-foundation.md`
§Boundaries asks first for any API that bills; the authorization covers the wrapper calls §Spend
envelope names and nothing else. Plan gate is `plan-reviewer-sol` (money and the data model).

## Source of the series

Everything reads `gold.exec_daily` (`docs/model/dictionary.md`): 1,797 rows, one per
`service_date`, 215,640 bytes, bounds 2017-12-31..2022-12-01, contiguous - the row count equals
the day span, so no gap-filling rule is needed and none is written. `trips` is `COUNT(*)` of
accepted silver rows.

Two consequences, repeated on the page and in the report:

- **Accepted pickups, not demand.** A trip never taken is not in the data. The series is completed
  demand; the forecast is of completed demand. §5 of the source states the same limit for the
  allocation engine.
- **The series carries the pandemic.** 2020 bottoms at 4,218 trips on 2020-04-12 against a 2019
  peak of 364,897 on 2019-03-09. The model is fitted to that, not to a normal year, and the holdout
  (autumn 2022) is a recovery period. No result here generalizes to a normal year.

## Frozen holdout and windows

| Window | Dates | Days | Use |
|---|---|---|---|
| Training (eval model) | 2017-12-31..2022-09-08 | 1,713 | `m_demand_daily_eval` trains on exactly these rows |
| **Holdout** | **2022-09-09..2022-12-01** | **84** | scored once; never in any eval model's input |
| Delivery model | 2017-12-31..2022-12-01 | 1,797 | `m_demand_daily_live` trains on all rows |
| Forward horizon | 2022-12-02..2022-12-15 | 14 | modelled only; nothing to measure it against |

The holdout is frozen by this spec. Moving it, shortening it, or scoring the eval model on rows it
saw is a spec change, recorded in `docs/decisions.md`, never an edit to reach a better number.

## Partial-day rule (written 2026-12-06, before any recomputation)

The source series ends on 2022-12-01 with 45 accepted trips against 108,941 the day before. That is
a partial day at the data boundary, not a demand collapse, and it sits inside the frozen 84-day
holdout. Leaving it in the metrics lets one truncated day own the percentage and inflate both MAEs.
This rule is written before the recomputation it governs, and it is applied to **both experiments**
identically.

**Definition.** A calendar day `d` in `gold.exec_daily` is a *partial day* when

```
trips(d)  <  0.10 * median( trips(d - 7k) for k = 1..8 )
```

- "Preceding 8 weeks" means the same weekday on each of the eight prior weeks, `d-7..d-56`.
- The median over eight values is the arithmetic mean of the 4th and 5th ordered values.
- A day is judgeable only when all eight preceding same-weekday observations exist, so the first
  56 days of the series (2017-12-31..2018-02-24) are outside the rule and are never flagged.
- The threshold is strictly below: a day exactly at 10% is retained.

**What it excludes.** A flagged day is excluded from the *evaluation* of every experiment on the
retained window: its contribution to holdout MAE, MAPE, MASE, MASE_naive and Relative MAE is removed
for the model **and** for the seasonal-naive baseline at the same time. Never one side only, never
one experiment only. `n` is restated as the retained day count and the excluded dates are named.

**What it does not exclude.** It does not remove a day from a model's training input after the fact.
A model that was already trained saw every row in its window, including any flagged day; un-training
it would mean retraining and a different model, which this arc does not do. If the series-wide sweep
finds a flagged day inside a training window, the record says so and says the model saw it.

**What it does not rewrite.** The frozen holdout calendar, the frozen eval case values and the two
already-published frozen tables are history. The rule produces a **third** table, the corrected pair,
published beside them and never in place of them. Editing a frozen case value to a
rule-corrected number would destroy the frozen record the correction is measured against.

**Same `D`, applied to the retained window.** `D` keeps its production formula (mean absolute
364-day seasonal difference over the training window, same 364 lag). If the sweep finds no flagged
day inside a training window, the retained-window `D` equals the frozen `D` and both figures are
stated to prove that. If a flagged day does fall inside one, the retained-window `D` is reported
separately from the frozen `D`, with the excluded dates named, and both are published.

**No rerun for a better number.** The corrected metrics reuse the frozen model artefacts and the same
forecast values; they do not retrain, retune, or choose a better window. Experiment 1's corrected
figures read `gold.forecast_daily` so `f_t` is the value already published; experiment 2 re-reads
`ML.FORECAST` on the existing model at the same horizon, which is deterministic for a trained model.
If experiment 1 still loses to the baseline under the rule, the corrected table says so.

## Metrics, by formula

`n = 84` holdout days. `y_t` is `gold.exec_daily.trips`; `f_t` is the eval model's
`forecast_value`; `b_t` is the seasonal-naive baseline.

| Metric | Formula | Note |
|---|---|---|
| MAE | `(1/n) * SUM(ABS(y_t - f_t))` | trips; the headline error |
| MAPE | `(100/n) * SUM(ABS(y_t - f_t) / y_t)` | percent; every holdout `y_t` > 0 is proved by `forecast_holdout_coverage`, so no zero denominator is possible |
| `D` | `(1/1349) * SUM(ABS(y_t - y_{t-364}))` over the 1,349 dates `t` in 2018-12-30..2022-09-08 | in-sample mean absolute 364-day seasonal difference; 364 = 52 weeks, same weekday. The count is `1,713 - 364 = 1,349` lag pairs, and the mean is over the pairs, not over the 1,713 training days |
| MASE | `MAE_model / D` | the model's error scaled by in-sample seasonal error |
| MASE_naive | `MAE_naive / D` | same `D`; the two MASE values share one denominator |
| Relative MAE | `MAE_model / MAE_naive` | the "vs a simple baseline" number §6 asks for; < 1 means the model beat the naive |

Zero divisors: if `D = 0` or `MAE_naive = 0`, MASE and Relative MAE are reported as `n/a`
(undefined), never as 0 or infinity, and the arc stops - either value would mean the series
degenerated, not that the model won.

**Primary metrics are MAE and MASE; MAPE is a diagnostic, not a headline.** With holdout actuals
near zero (the 2022-12-01 boundary day, and a same-weekday median below 75,000 in late 2022), one
small denominator can own the whole percentage: the frozen 84-day MAPE is 3,809.58% and one day is
essentially all of it. MAPE stays in the record for both experiments and is never reported as
accuracy, and never as the number a result is judged by.

Rules that keep the comparison honest:

- `D` is computed once, from the training window, by `sql/exports/forecast_mase_denominator.sql`,
  and both sides divide by that same number. It is never recomputed per model.
- A negative or zero forecast is reported as-is, never clipped. A clipped forecast is not scored.
- `f_t` and `b_t` are never fitted on the holdout, smoothed, or re-run after the number is known.
  A4 designates the publishable run (§Provenance) before it reads the score.
- `sql/tests/test_forecast_metric_fixture.sql` exercises the **production divisor**, not a toy
  one: it generates the 1,713 training dates 2017-12-31..2022-09-08, sets `trips` to the day index,
  and computes `D` over the 1,349 dates that have a `t-364` pair (the first 364 dates are excluded
  because no lag exists). With `trips = t`, every pair difference is 364, so **`D = 364` exactly**
  by hand: `(1/1349) * 1349 * 364`. The fixture returns a row unless the recomputation yields
  1,349 pairs, 364 excluded and 364.0. It also runs both zero-divisor branches: a constant series
  (`D = 0`) must report MASE as `n/a`, and a perfect baseline (`MAE_naive = 0`) must report
  Relative MAE as `n/a`; a 0, an infinity or a NULL in their place returns a row. The live numbers
  are then arithmetic on a proved routine, not a formula nobody executed.

## Baseline

`sql/exports/forecast_baseline_holdout.sql` is plain SQL, no model: for each holdout date `t`,
`b_t = y_{t-364}` - same weekday, 52 weeks back, an actual observation from `gold.exec_daily`, not a
prediction. The baseline is fully deterministic, so its holdout MAE is a frozen eval case.

> **Correction, 2026-12-06 (Daniel's ruling).** The 84-row lag payload was previously written here
> as `sql/evals/forecast_baseline_holdout.sql` (and earlier drafts as `sql/tests/`). It is neither an
> eval nor a test: an eval returns one scalar and a test returns offending rows, while this returns
> **84 expected rows** - data, not a pass/fail shape. It now lives at
> `sql/exports/forecast_baseline_holdout.sql`, a directory the gate does not discovery-scan. Only its
> one-value reduction, `sql/evals/forecast_baseline_mae_holdout.sql`, stays an eval case. The path in
> the file list below is corrected to match; no metric, window or frozen value changed.

Its 84-row result is not the gate's one-value contract: `forecast_baseline_mae_holdout.sql` is a
separate scalar file that reduces the same lag to one number, and
`test_forecast_baseline_lag.sql` independently recomputes the lag for every holdout date straight
from `gold.exec_daily` and returns rows when `gold.forecast_daily.baseline_trips` differs from it.

## Experiment 2 (pre-registered 2026-12-06, amended 2026-12-06)

Daniel approved a second framing of the same question, to be reported side by side with experiment 1
and never in place of it. These parameters are frozen before any job runs; a deviation is a report to
Daniel, not an edit made to reach a number.

**Amendment, 2026-12-06 — before any job, 0 B spent on the first draft.** The first draft was
arithmetically inconsistent: it trained through 2022-09-08 while asking a 28-day horizon to reach a
holdout starting 2022-11-04. ML.FORECAST begins at the first day after a model's last training
timestamp, so that model forecasts 2022-09-09..2022-10-06 and cannot reach the frozen holdout 57 days
later. The **training end was moved to 2022-11-03**, the day before the holdout, so the 28-day horizon
exactly spans 2022-11-04..2022-12-01. The holdout and the 28-day horizon are unchanged. This is a
correction to a pre-registration made **before any job was submitted and with 0 B spent on the first
version** (`docs/costs/forecast.md` records the 0 B), not a post-hoc tune of a measured result: no
model had been trained and no number existed to reach for.

| Parameter | Experiment 2 |
|---|---|
| Target and grain | `gold.exec_daily`, daily accepted trips - identical to experiment 1 |
| Training window | 2021-01-01..2022-11-03; the 2020 collapse is excluded by the framing, not by post-hoc filtering |
| Holdout | 2022-11-04..2022-12-01 (the last 28 days of the series), frozen now |
| Horizon | 28 days, so one horizon holds a whole holdout rather than experiment 1's 84-day extrapolation |
| Baseline | same weekday 52 weeks back (lag 364) on the same 28 days - identical definition |
| Metrics | MAE, MAPE, MASE, with `D` computed by the same production divisor formula; no new formulas |
| Reporting | both experiments published side by side; experiment 2 is a second framing, not the result; the page names each window and horizon |

`D` for experiment 2 is the production formula - mean absolute 364-day seasonal difference over the
training window, same 364 lag - applied to experiment 2's own training window 2021-01-01..2022-11-03,
exactly as experiment 1 applies it to its own window. That window is 672 dates, so it yields 308 lag
pairs and its own `D`; two windows, two `D` values, both reported in `docs/costs/forecast.md`. MAE and
MAPE are the experiment-1 formulas over the 28 holdout days; MASE divides each MAE by that one `D`. No
third framing without Daniel.

**Execution status: run, 2026-12-06.** The governed jobs and their figures are recorded in
`docs/costs/forecast.md` §Experiment 2 - model `gold.m_demand_daily_exp2`, scoring job
`fleetiq_20261206_114255_23f3ca`.

## Models, tables and storage

| Object | Definition |
|---|---|
| `gold.m_demand_daily_eval` | `CREATE MODEL`, `model_type='ARIMA_PLUS'`, input `SELECT service_date, trips FROM gold.exec_daily WHERE service_date <= '2022-09-08'`, no `time_series_id` (one series) |
| `gold.m_demand_daily_live` | same, window `<= '2022-12-01'`; the delivery model |
| `gold.forecast_daily` | materialised table, grain `(model_version, forecast_date)`, exactly 98 rows = 84 `'eval'` + 14 `'live'` |

`gold.forecast_daily` fields: `model_version` STRING ('eval'|'live'), `model_job_id` STRING (the verified `CREATE_MODEL` job id, never retyped), `forecast_date` DATE, `forecast_trips`
FLOAT64, `interval_lower` FLOAT64, `interval_upper` FLOAT64, `actual_trips` INT64 (holdout rows
only, NULL on forward rows), `baseline_trips` INT64 (holdout rows only), `is_modelled` BOOL
(TRUE on every row - the label travels with the data, not only with the page).

Not partitioned, not clustered: two 84-day/14-day ranges of 98 rows have nothing to prune.

**Storage estimate, written before creation.** At most 200 B per row logical (five 8-byte numerics,
one 40-byte horizon label, one 40-byte `model_job_id`, a DATE, a BOOL), 98 rows => **<= 19.6 KB,
budgeted at 64 KiB** including metadata and padding. **Model bytes cannot be read back by
`preflight.ps1`**: BigQuery's Model resource exposes no size field and that script enumerates
tables, so model storage is held as the reserve below, never as a measurement.

**Daniel's ruling, 2026-12-06, on storage admission (criterion 3).** A 512 MiB unmeasured reserve
**is admissible**, on three conditions: it is labelled unmeasured, never reported as zero or as a
measurement; it is bounded, so the arc stops and reports if measured owned storage on the project
crosses 512 MiB; and the record states that model bytes cannot be read back by `preflight.ps1`, so
the reserve is an admission rule and not an estimate.

Admission, then: `table bytes (~210.6 MiB today + 64 KiB) + 512 MiB reserve + 64 KiB scratch <= 8 GiB
(8,589,934,592 B)`. The check runs twice: `./scripts/preflight.ps1` before any `CREATE`, and after
the build the same inventory is read again so the table delta is on the record. If the inventory
cannot be read, the arc stops - unreadable is not zero.

## Spend envelope

Daniel's authorization is "under 1 GiB" for the arc, and revision 3's eight-job figure was not that
bound. This revision enumerates **every wrapper invocation the arc will make**, one row each, caps
each payload job at its own `-MaxBytes`, and charges each call the guard's **own 100 MiB cap**
(104,857,600 B) rather than the observed average. Every query goes through `scripts/bq.ps1`; no
fractional `-MaxGiB` is relied on for a cap that must not truncate.

A wrapper call runs one guard query and then one payload job. The table counts the eight payload
files, the five tests, the five eval cases (the baseline scalar MAE file is both a payload and the
fifth eval case, so it is counted once), the scratch create and drop, one provenance read of
`INFORMATION_SCHEMA.JOBS`, and the three negative-proof re-runs.

| # | Wrapper invocation | Count | Payload cap each | Payload worst case | Guard worst case (100 MiB each) |
|---|---|---|---|---|---|
| 1 | model training (`gold_forecast_model_eval.sql`, `gold_forecast_model_live.sql`) | 2 | 268,435,456 B | 536,870,912 B | 209,715,200 B |
| 2 | materialise `gold.forecast_daily` | 1 | 67,108,864 B | 67,108,864 B | 104,857,600 B |
| 3 | score the holdout | 1 | 50,331,648 B | 50,331,648 B | 104,857,600 B |
| 4 | baseline lag | 1 | 50,331,648 B | 50,331,648 B | 104,857,600 B |
| 5 | baseline scalar MAE (also the fifth eval case) | 1 | 50,331,648 B | 50,331,648 B | 104,857,600 B |
| 6 | MASE denominator | 1 | 50,331,648 B | 50,331,648 B | 104,857,600 B |
| 7 | forecast extract | 1 | 67,108,864 B | 67,108,864 B | 104,857,600 B |
| 8 | scratch create | 1 | 50,331,648 B | 50,331,648 B | 104,857,600 B |
| 9 | scratch drop | 1 | 50,331,648 B | 50,331,648 B | 104,857,600 B |
| 10 | provenance read (`INFORMATION_SCHEMA.JOBS`, one query for both models) | 1 | 50,331,648 B | 50,331,648 B | 104,857,600 B |
| 11 | five tests, production | 5 | 50,331,648 B | 251,658,240 B | 524,288,000 B |
| 12 | four remaining evals | 4 | 50,331,648 B | 201,326,592 B | 419,430,400 B |
| 13 | negative-proof re-runs (calendar, values, band_endpoints) | 3 | 50,331,648 B | 150,994,944 B | 314,572,800 B |
| | **Total** | **23** | | **1,627,389,952 B** | **2,411,724,800 B** |

**The sum, in bytes.** 1,627,389,952 B payload + 2,411,724,800 B guard =
**4,039,114,752 B = 3,852 MiB**. With the two model calls at 256 MiB, the materialisation and the
extract at 64 MiB each, and the other 19 at 48 MiB, that is exactly
`2 x (256 + 100) + 2 x (64 + 100) + 19 x (48 + 100) = 712 + 328 + 2,812 = 3,852 MiB`; the arithmetic
is integer MiB, so no rounding hides a byte.

**Why row 2 is 64 MiB, not 48 MiB (Daniel, 2026-12-06, D41).** The first materialisation ran at the
48 MiB row and was refused before scanning: BigQuery requires **52,428,800 B** of billed bytes for
that job, so a 50,331,648 B cap could never have bought it. The 48 MiB figure sat below the engine's
50 MiB minimum, so the refusal was the cap working as designed, not a failed job or a broken query.
Daniel raised this one row to **67,108,864 B (64 MiB)** - 16,777,216 B more - and kept the 4 GiB
ceiling where it was: the retry is capped at 64 MiB, still lands inside 4,294,967,296 B, and only
row 2 moves.

**Why row 7 is now 64 MiB too (Daniel, 2026-12-06, D43).** The forecast extract reads
`gold.forecast_daily` and returned 126 rows; its first run at 50,331,648 B wrote no bill, and the
same 52,428,800 B engine minimum applies. D43 raises row 7 alone from 50,331,648 B to
67,108,864 B, the same class as D41; every other row keeps its cap and the 4 GiB ceiling does not
move.

**Ceiling proposed: 4 GiB = 4,294,967,296 B = 4,096 MiB.** The rev-3 960 MiB figure could not hold
even the list it named: the five tests and the scratch pair add seven guard fees before any billed
payload, and it charged each guard 20,971,520 B rather than its 100 MiB cap. 4 GiB is the smallest
round ceiling above the 3,852 MiB hard bound; headroom is **255,852,544 B = 244 MiB**. December
month-to-date is **45.14 GiB of 250 GiB**, so a 3.76 GiB worst case is affordable; at the on-demand
rate it is about **$0.025**. Daniel rules on the ceiling in D39 and has accepted the record; the
milestone reviewer must re-run this arithmetic on the final tree. `tasks/plan-m04-m05.md` §Spend
estimate now carries the same 4 GiB figure.

**Pre-submission check, before every invocation.** Read `spent` as the sum of `bytes_billed` for
this arc's jobs from `docs/costs/run-log.csv`, guard rows included. Read `next` as
104,857,600 + the cap of the job about to run. Submit only if

```
spent + next <= 4,294,967,296
```

Arithmetic:

- first job (model eval): `0 + 104,857,600 + 268,435,456 = 373,293,056 B` (356 MiB) -> pass;
- last invocation in the worst case: `3,883,925,504 + 155,189,248 = 4,039,114,752 B` (3,852 MiB)
  -> pass, with 255,852,544 B (244 MiB) left;
- a missing or unparseable `bytes_billed` makes `spent` unknown; an unknown spend is the ceiling,
  so the submission is refused (D37: unreadable is not zero).

A guard refusal stops the arc and is reported; a cap is never raised to get past it.

**Training billing is not the source scan.** Automatic ARIMA fits a set of candidate models, so a
`CREATE MODEL` job can bill more than the 215,640 B it reads, and `--maximum_bytes_billed` bounds
the billed bytes of that job rather than a dollar amount. Handling, fail-closed:

- the cap is set before submission, per row above;
- after each job the wrapper's row in `docs/costs/run-log.csv` is the billing evidence - job id,
  `bytes_billed`, `cap_bytes`;
- if a job's billed bytes are unreadable, or exceed its cap, or the run-log row is missing, the arc
  **stops before the next job** and comes back to Daniel. D37's rule applies: unreadable spend is
  not zero;
- a rejected or failed training job is **not** retried without Daniel's word - it charged its cap.

**The standing gate is outside this envelope.** `scripts/gate.ps1` runs
`test_gold_oracle.sql` at a 25 GiB cap on every run, and that test re-reads silver: the recorded
2026-11-26 run billed **18,344 MiB** (about $0.11). That is a per-run cost of the existing suite,
not this arc's work. So: M-04's own wrapper calls stay under the proposed 4 GiB ceiling; the
milestone's full-gate run is a separate spend of about 18.3 GiB that **Daniel approves or
declines**, and until he rules, the gate is not run for this arc and M-04 is not declared PASS. No
cache hit is assumed to avoid it.

## Provenance: what the published model trained on

A substring is not proof: a widened query can contain `service_date <= '2022-09-08'` and still
train on every row. The predicate is therefore the **whole body, compared by hash**, plus a
model-scoped key. Per model, A2 records all four before moving on:

1. the **submitted training SQL**: path, sha256, and the run-log row the wrapper wrote;
2. the **job that created the model**, read from `region-US.INFORMATION_SCHEMA.JOBS` filtered by
   `statement_type = 'CREATE_MODEL'` and `destination_table.table_id = '<model>'`; exactly one job
   must match, and it must predate the model's first use. The frozen ids are
   `fleetiq_20261206_105736_2cd3d4` for `m_demand_daily_eval` and
   `fleetiq_20261206_105809_7c6ae0` for `m_demand_daily_live`;
3. that job's stored `query`, whose **body** (the text after the first marker line) is compared to
   the submitted file by whole-body hash: A2 passes only when
   `sha256(stored_body) == sha256(submitted_body)` **and** the two bodies are byte-identical. There
   is no substring check and no cutoff-presence check, so a stored body that keeps
   `service_date <= '2022-09-08'` and appends a second widening branch - `OR TRUE`, a
   `UNION ALL SELECT ...`, an extra `OR service_date > ...` - differs from the approved body and
   fails A2; so does any removed byte, reordered predicate or different cutoff. A missing job, an
   empty or unreadable body, or more than one matching `CREATE_MODEL` job fails A2 as well; the
   query must also not contain the other model's name. The two frozen hashes, encoded in
   `sql/tests/test_forecast_provenance.sql`, are
   `18a6b3142f53965bdf27b6ead91a87c89a0faeec6a25eae0d2c4aceceecd1b64` (eval) and
   `0aeab9cd92567d04af385eb2d0702486ac82a2f8d5025caf9a2eb9ffb9d1b841` (live);
4. the **model job id written into every materialised row**: `gold.forecast_daily.model_job_id`
   is the verified `CREATE_MODEL` job id for that row's model, set by the materialisation job, not
   retyped. `test_forecast_provenance.sql` recomputes the two ids from `INFORMATION_SCHEMA.JOBS`
   and returns a row when a forecast row's `model_job_id` is not one of them, or does not match its
   `model_version`.

The job id, the body hash, the predicate and the billed bytes are quoted in the ledger row and in
`docs/costs/forecast.md`. A model whose creation job cannot be found, whose stored body is not
byte-identical to the approved file (a widened branch and all), or whose materialised rows carry no
verified id fails A2: the forecast is not built from it.

**One publishable run, bound to the verified eval job id.** `forecast_model_holdout.sql` carries
its own guard, so naming the model is not proof it is the verified one. The file reads the eval
model's **current** `CREATE_MODEL` job id from `region-US.INFORMATION_SCHEMA.JOBS` (`current_job`),
compares it to the approved id A2 recorded (`approved`: `fleetiq_20261206_105736_2cd3d4`), counts
the match (`gate`), and emits a score only when `gate.ok = 1`. A model recreated since A2 has a
different creation job id, `gate.ok` is 0, and the query returns no row at all. The only model
reference is `gold.m_demand_daily_eval`; no `ML.FORECAST` or `ML.EVALUATE` on
`gold.m_demand_daily_live` appears.

`forecast_exp2_model_holdout.sql` uses the same `approved` / `current_job` / `gate` CTEs, bound to
experiment 2's `CREATE_MODEL` job id `fleetiq_20261206_114153_2e1251` on `gold.m_demand_daily_exp2`,
so experiment 2's score is refused the same way if its model is rebuilt.

The binding was proved, not asserted. Each scoring file ran once for its published score -
`fleetiq_20261206_132151_2ea011` (exp 1) and `fleetiq_20261206_132256_94c337` (exp 2) - and a copy
of each bound to a wrong job id was run against the same model (`fleetiq_20261206_132225_d7dc60`,
`fleetiq_20261206_132326_f13720`); the wrong-id copies emitted no score, which is the guard firing.
The scoring job runs once with `-NoCache`; its id and the verified eval job id are written into the
ledger row *before* its output is read. That job is the only publishable run. If it must run again
for a defect, the ledger records the defect and both scores are published; a rerun because the first
number was disappointing is not a defect.

The export does not produce published metrics. `sql/exports/forecast_extract.sql` copies the score
jobs' figures unchanged and emits them as `source: "recorded"` with the producing job id; it
recomputes the same figures only as a check, and emits nothing at all when any recomputed value
differs or either model gate fires. Both negative cases are recorded: a perturbed forecast value
(`fleetiq_20261207_074644_5d7f0c`) and all-wrong approved ids (`fleetiq_20261207_074721_9eebd3`),
each returning zero rows. The export job id is never written into the payload.

## Testing strategy

Tests are SQL returning the offending rows; empty = pass. All five are added to
`evals/manifest.psd1`, or the gate fails an unlisted file.

| File | Returns rows when |
|---|---|
| `sql/tests/test_forecast_calendar.sql` | the set of `(model_version, forecast_date)` differs from the expected calendar in either direction, or a key repeats - expected pairs built by `UNION ALL` of the two `GENERATE_DATE_ARRAY` ranges, compared with `EXCEPT` both ways, so a shifted date and a missing date both fail |
| `sql/tests/test_forecast_values.sql` | `forecast_trips` is NULL; `interval_lower` OR `interval_upper` is NULL; `interval_lower > forecast_trips` or `forecast_trips > interval_upper`; `is_modelled` is not TRUE; an `'eval'` row has NULL `actual_trips`/`baseline_trips` or `actual_trips <= 0`; a `'live'` row has non-NULL `actual_trips` or `baseline_trips`. The NULL test is explicit: a three-valued comparison would otherwise pass the row |
| `sql/tests/test_forecast_baseline_lag.sql` | a holdout row's `baseline_trips` differs from `gold.exec_daily.trips` at `forecast_date - 364` |
| `sql/tests/test_forecast_metric_fixture.sql` | the production divisor returns other than 1,349 lag pairs, 364 excluded or `D = 364` over the generated 1,713-date series; or a zero divisor yields anything but `n/a` |
| `sql/tests/test_forecast_provenance.sql` | a `gold.forecast_daily.model_job_id` is NULL, is not one of the two `CREATE_MODEL` job ids read from `region-US.INFORMATION_SCHEMA.JOBS`, or does not match its `model_version`; also returns a row when a verified job's stored body hash differs from its submitted file |

**Negative proof.** Before A4 closes, a temporary copy of `gold.forecast_daily` is written to
`bench.forecast_scratch` (98 rows, 3-hour expiration, <= 64 KiB) with three mutations: one holdout
date moved +1 day, one `actual_trips` set to 0, and one `interval_upper` set to NULL.
`test_forecast_calendar`, `test_forecast_values` and the `forecast_band_endpoints` eval must each
return >= 1 row against it; the scratch table is then dropped with
`sql/bench/forecast_scratch_drop.sql` and its absence proved with `bq show` (the M-02b pattern).
Every quoted line goes in the ledger row.

New eval cases in `evals/cases.psd1` (21 -> 26), each a **separate scalar file**, each registered
in both the case list and `evals/manifest.psd1`:

| Case | File | Expected | Why it is frozen |
|---|---|---|---|
| `forecast_daily_rows` | `forecast_daily_rows.sql` | 98 | both horizons present at the right count |
| `forecast_holdout_days` | `forecast_holdout_days.sql` | 84 | the frozen holdout, not a shorter one |
| `forecast_holdout_coverage` | `forecast_holdout_coverage.sql` | 0 | holdout dates on the expected 84-day calendar with no forecast row, or with `actual_trips` NULL or <= 0 - so a zero-denominator MAPE cannot pass, and a dropped date cannot be replaced by a later one |
| `forecast_band_endpoints` | `forecast_band_endpoints.sql` | 0 | any row whose `interval_lower` or `interval_upper` is NULL - an explicit count, because a NULL comparison passes silently |
| `forecast_baseline_mae_holdout` | `forecast_baseline_mae_holdout.sql` | written from A3's own printed run, never guessed | deterministic SQL over frozen data |

The model's MAE, MAPE and MASE are **not** frozen as eval cases: `ARIMA_PLUS` training is not
bit-identical across runs, and freezing a value a retrain may move would push the next person to
edit the case. They are recorded with their job ids in `docs/costs/forecast.md`; the structural
cases above prove the table they came from has the right shape and window.

## Page: who ships chart 04

The plan reserves page edits for one pass at Arc C (M-06). This spec follows that: **Arc A ships the
data and the extract, Arc C ships the chart in `site/index.html`.**

- A5 produces `site/data/forecast.json` from `sql/exports/forecast_extract.sql` - one capped query -
  and the extract's sha256 must equal the run-log `sha256` for the job that produced it (the M-03
  pattern). Row count and every field mirror `gold.forecast_daily`; no value is retyped. The file is
  44,006 B from job `fleetiq_20261207_074505_f3139d` (126 rows, 52,428,800 billed of a 67,108,864
  cap), byte-for-byte the captured cell `docs/evidence/forecast-extract-cell.json` (sha
  `03c84a51...9b8c`), and the extract's sha256 equals that job's run-log row.
- Arc C's acceptance carries the browser proof, restated here so nothing is dropped between arcs:
  Playwright on `file://` with network blocked; chart 04 shows holdout actual, model forecast, the
  naive baseline as a second line, the 90% band, the 14 forward days visually separated, a visible
  "modelled" label and the limitation sentence; keyboard-only focus reaches the chart and its tool
  readout; console 0 messages and 0 page errors at 1440x900 and 390x844.

## Files this arc writes

`tasks/plan-m04-m05.md` names A5 as a page chart; this spec moves the page edit to Arc C and keeps
the data in Arc A, which is the only reading of the plan's "page edits land serially in one pass at
C" that holds. That deviation is reported to Daniel.

> **Correction, 2026-12-06 (path defect found in A4).** The file list below placed
> `forecast_model_holdout.sql` and `forecast_mase_denominator.sql` under `sql/evals/`. They live
> under **`sql/exports/`**, because discovery requires a frozen case for every file in `sql/evals/`,
> and the model metrics must not be frozen: a retrained model returns a different number, so a
> case value would be rewritten to reach green. `sql/exports/` is not discovery-scanned. The two
> list entries are corrected to match; no query, window, metric or frozen value changed, and the
> one scalar the gate does check remains `sql/evals/forecast_baseline_mae_holdout.sql`.

Exact files - no globs, and no change to `scripts/build.ps1` (routine builds must not submit
training; every paid job is an explicit `bq.ps1` call named in the ledger):

```
sql/gold/gold_forecast_model_eval.sql
sql/gold/gold_forecast_model_live.sql
sql/gold/gold_forecast_daily.sql
sql/exports/forecast_model_holdout.sql
sql/exports/forecast_baseline_holdout.sql
sql/evals/forecast_baseline_mae_holdout.sql
sql/exports/forecast_mase_denominator.sql
sql/evals/forecast_daily_rows.sql
sql/evals/forecast_holdout_days.sql
sql/evals/forecast_holdout_coverage.sql
sql/evals/forecast_band_endpoints.sql
sql/exports/forecast_extract.sql
sql/tests/test_forecast_calendar.sql
sql/tests/test_forecast_values.sql
sql/tests/test_forecast_baseline_lag.sql
sql/tests/test_forecast_metric_fixture.sql
sql/tests/test_forecast_provenance.sql
sql/bench/forecast_scratch.sql
sql/bench/forecast_scratch_drop.sql
evals/cases.psd1            (+5 cases, existing values untouched)
evals/manifest.psd1         (+5 tests, +5 evals)
site/data/forecast.json     (new, from the extract)
docs/costs/forecast.md      (new: metrics, job ids, windows, limitations)
docs/costs/run-log.csv      (the wrapper's rows; evidence, appended not retyped)
tasks/todo.md               (ledger rows, quoted output)
```

## Boundaries

- **Always**: cap every query; one statement per file; record the job id for every published number;
  label every forecast row and figure modelled; stop on unreadable spend.
- **Ask first**: a third training job, a retry of a rejected job, a different holdout, a horizon
  longer than 14, any model other than ARIMA_PLUS, the full-gate run and its ~18.3 GiB.
- **Never**: train an eval model on holdout rows; score the holdout twice and publish the better
  run; clip a forecast; present MAPE as accuracy on a normal year; call the forward horizon a
  result; widen a test to turn it green; edit a frozen case value.

## Success criteria

1. `gold.forecast_daily` holds exactly 98 rows: 84 `'eval'` on 2022-09-09..2022-12-01 and 14
   `'live'` on 2022-12-02..2022-12-15, every row `is_modelled = TRUE`, set-equal to the expected
   calendar both ways.
2. Each model's `CREATE_MODEL` job is quoted from `region-US.INFORMATION_SCHEMA.JOBS`; its stored
   body hashes to the submitted file, so a widened branch cannot pass, and every
   `gold.forecast_daily` row carries that verified `model_job_id`.
3. Every wrapper invocation in §Spend envelope - 23 calls, payload and guard - is capped at
   4,039,114,752 B (3,852 MiB), billed under the proposed 4 GiB ceiling with the pre-submission
   check applied before each call, and each job inside its own cap; the inventory readback shows
   the table inside 64 KiB and the 512 MiB reserve labelled unmeasured; owned storage under 8 GiB.
4. `docs/costs/forecast.md` carries MAE, MAPE, MASE, MASE_naive and Relative MAE for model and
   baseline, the `D` value and its 1,349 pairs, the verified `model_job_id`s, the publishable job
   id, the window table from this spec, and the limitations below.
5. `./scripts/gate.ps1` ends green, `tests 19/19 evals 26/26`, exit 0, new tests and cases
   discovered both ways, the negative proof quoted - **after Daniel approves the full-gate spend**;
   until then this criterion is open and M-04 is not PASS.
6. `site/data/forecast.json` reconciles to `gold.forecast_daily` and its extract hash matches the
   run-log row; chart 04 lands at Arc C against the acceptance in §Page.

## Limitations the report and the page must state

- Completed pickups are not total demand: no refused request, no idle vehicle, no cost.
- The series is pandemic-shaped; 4,218 trips on 2020-04-12 is real data the model fits, and the 2022
  holdout is a recovery period. This error is not an error for a normal year.
- The forward 14 days are a model output with no observation behind them; no measured accuracy is
  claimed for them.
- MAPE over-weights quiet days because it divides by `y_t`; MAE and MASE are reported beside it.
- Automatic ARIMA picks from multiple candidates; the reported error belongs to one fitted model,
  not to "our best of many runs", and §Provenance is what keeps that true.

## Out of scope

Zone-level or borough-level forecast (Arc B reads the zone marts for allocation, not forecasting);
anomaly detection; weather; any table other than `gold.forecast_daily` and the temporary scratch
copy; the Data Studio canvas (D38); publishing.

## Open questions

- `holiday_region='US'`: accepted or refused by this BigQuery version - answered by A2's job output.
- The full-gate spend (~18.3 GiB): Daniel's call, and criterion 5 waits on it.
- Whether the page's 14 forward days read well beside the holdout at 390 px is a rendering question
  for Arc C.

## Review record

**Plan gate round 3, 2026-12-06 - `plan-reviewer-sol` REVISE; findings 1 and 2 fixed in revision
3a.** Finding 1 was the spend envelope: 960 MiB held only because it charged one guard per payload
job at the observed 20,971,520 B and omitted the tests, the scratch pair and the eval runs.
Finding 2 was weak provenance predicates; they are now whole-body equality for A2 (any added
widening branch fails) and a scoring run bound to the verified eval job id for A4.

**Defect in the gate response, recorded - not a green light and not a fifth finding.** The round-3
response marked only findings 1 and 2; findings 3-6 were left neither closed nor not-closed, so the
response is incomplete and cannot be read as a CLEAR. The same response added a "one change" note
and two checks that were new scope after Daniel's no-new-scope instruction; new scope in a fix
round is a process defect, recorded here as such. Daniel's 2026-12-06 ruling (D39) accepts the
record and authorizes the build without a CLEAR. The milestone may not be signed as if the plan
gate had passed, and the milestone reviewer must verify the budget arithmetic above and both
predicates on the final tree.
