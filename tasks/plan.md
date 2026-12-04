# Plan — M-01: data foundation, checkpoint

Spec: `docs/specs/SPEC-data-foundation.md`. Ledger: `tasks/todo.md` (created in S1).
Revision 7 — scope cut by Helm: S1–S9 only. `tasks/plan-m02.md` is NOT APPROVED.
Answers the r6 review (DeepSeek V4.1 Flash 1017): `build.ps1` given an owner, S2c made
observation-only, frozen-value source pinned, the S5 seam named, budget readback filed, numbers
printed instead of tokens, evidence landing named, storage guard assigned.

Approval on record: Daniel, 2026-11-21 — project under `012264-93D14B-CC1204`, BigQuery only,
budget alert, nothing billable beyond the free tier.

## Slice seam

- **Slice A (S1–S5):** project, APIs, readbacks, budget, wrapper, four datasets. Proves money
  safety. Independently testable.
- **Slice B (S6–S9):** bronze, silver + counters, fixture, injection, tests, gate. Depends on A
  only through the datasets.
Both run in this round, A's checks before B's first query.

## Cost sequence — no job before the budget readback

1. **S2** create project, no job; read back `lifecycleState`; link billing; read back
   `billingEnabled: true`.
2. **S2b** enable `bigquery.googleapis.com` if absent (`gcloud services list --enabled` first,
   pasted). Enabling is free; a job is not.
3. **S2c** observation only, **no query**: `gcloud billing accounts describe 012264-93D14B-CC1204`
   and record that it carries no usage figure. Conclusion: account-wide headroom is not
   observable without billing export; ceiling **250 GiB** project-side (D11).
4. **S3** budget: Daniel holds `roles/billing.admin` (read back 2026-11-21). Enable
   `billingbudgets.googleapis.com`; create `fleetiq-guard` (5 USD/month, thresholds 50 %, 100 %,
   forecasted 100 %, filter `projects/<id>`, default IAM recipients); read back filter, amount,
   three thresholds, route; paste it in `docs/runbook.md`.
5. **S4** `scripts/bq.ps1`; `SELECT 1` is the first FleetIQ job (`bytes_billed = 0`).
6. **S5** four datasets `bronze`, `silver`, `gold`, `bench` in `US`.

Guard: `bq.ps1` queries month-to-date billed bytes from `INFORMATION_SCHEMA.JOBS_BY_PROJECT`, sums
`IFNULL(statement_type,'') <> 'SCRIPT'` so each byte is counted once (D20), adds the guard query's own
fee, and refuses a job whose cap would push this project past 250 GiB. Malformed, truncated,
unattributable or unbilled metadata refuses at the submission boundary (D19, D22) and prints
"project guard; account-wide usage not observable".

## Steps

| # | Step | Files | Check that can fail |
|---|---|---|---|
| S1 | Repo spine + ledger + gate record | `README.md`, `AGENTS.md`, `NOW.md`, `HISTORY.md`, `tasks/todo.md`, `docs/specs/SPEC-map.md`, `docs/specs/SPEC-data-foundation.md`, `docs/specs/SPEC-executive-command-center.md`, `docs/specs/SPEC-geographic-demand-intelligence.md`, `docs/decisions.md` | `docs/specs` = map + 3 specs; dashboard specs `provisional` line 2; `NOW.md` carries the Sol `blocked` line with its quoted error; links resolve |
| S2 | Project + billing link | `scripts/setup.ps1`, `docs/runbook.md` | ACTIVE + `billingEnabled: true` |
| S2b | BigQuery API before any job | `scripts/setup.ps1`, `docs/runbook.md` | `gcloud services list --enabled` names it |
| S2c | Observation only | `docs/runbook.md`, `docs/decisions.md` | `billing accounts describe` output pasted; no `bq` call in this step |
| S3 | Budget | `scripts/setup.ps1`, `sql/00_setup/budget.json`, `docs/runbook.md` | Filter/amount/3 thresholds/route read back into `runbook.md` |
| S4 | Wrapper: cap, job id, ledger, guard | `scripts/bq.ps1`, `scripts/guard-attack.ps1`, `docs/costs/run-log.csv` | `SELECT 1` exit 0; 10 MB cap on a scan → exit 1; malformed, truncated, unknown-cost or over-budget metadata refuses with **zero payload calls** (`./scripts/guard-attack.ps1`); a failed job still writes a row; blind spot printed. The forged-CSV check is retired — the guard no longer reads the CSV (D17) |
| S5 | Four datasets, `US` | `sql/00_setup/datasets.sql` | `bq ls` exactly four; each `location: US` |
| S6 | Bronze view + `scripts/build.ps1` (phase runner) | `sql/bronze/bronze_yellow_trips.sql`, `scripts/build.ps1` | Per year equals that shard's `bq show numRows`; total 279,279,726; `build.ps1 -Phase bronze` exit 0 |
| S7 | Silver rules, counters frozen from the rule-table pass, `build.ps1 -Phase silver` | `sql/silver/silver_classify_body.sql`, `sql/silver/silver_build.sql`, `sql/silver/silver_yellow_trips_clean.sql`, `sql/silver/silver_reject_counts_print.sql`, `scripts/build.ps1`, `evals/cases.psd1` | Independent pass reproduces all seven; frozen values written from **that** pass; the view must match them; a zero counter must be proved live by the fixture (D15) |
| S8 | Fault injection, non-destructive | `scripts/gate.ps1`, `sql/tests/inject/inject_drop_negatives.sql` | Injection rewrites `bench.tmp_*`, never a deployed view; `drop-negatives` → exit 1; cleaned by `DROP TABLE` |
| S9 | 8 tests, 17 evals, gate + provenance | `sql/tests/test_bronze_per_year.sql`, `sql/tests/test_bronze_total.sql`, `sql/tests/test_counters_agree.sql`, `sql/tests/test_fixture_rules.sql`, `sql/tests/test_fixture_shape.sql`, `sql/tests/test_identity.sql`, `sql/tests/test_no_zero_counter.sql`, `sql/tests/test_rule_names.sql`, `scripts/gate.ps1`, `evals/cases.psd1`, `evals/manifest.psd1` | Contract below; the gate fails when discovery is not set-equal in either direction, when a ledger row is missing for this run, or when an executed file's job id does not carry that file's path and body hash; two identical bodies at different paths cannot share a job (D24) |

## File boundaries

Shipped SQL, by exact path — globs hide a missing or an extra file, so the gate asserts set
equality against `evals/manifest.psd1` and this list is the intent, not a pattern.

- Bronze: `sql/bronze/bronze_yellow_trips.sql`.
- Silver: `sql/silver/silver_classify_body.sql` (the only rule definition),
  `sql/silver/silver_build.sql`, `sql/silver/silver_yellow_trips_clean.sql`,
  `sql/silver/silver_reject_counts_print.sql`.
- Gold: `sql/gold/gold_build_facts_print.sql`.
- Setup: `sql/00_setup/datasets.sql`.
- Tests (declared in `evals/manifest.psd1`): `sql/tests/test_bronze_per_year.sql`,
  `sql/tests/test_bronze_total.sql`, `sql/tests/test_counters_agree.sql`,
  `sql/tests/test_fixture_rules.sql`, `sql/tests/test_fixture_shape.sql`,
  `sql/tests/test_identity.sql`, `sql/tests/test_no_zero_counter.sql`,
  `sql/tests/test_rule_names.sql`.
- Not tests, run by hand: `sql/tests/recompute_foundation.sql` (gate `-Recompute`),
  `sql/tests/holdout_boundary.sql` (six-hour holdout).
- Fixture: `sql/tests/fixture/fixture_load.sql` (15 rows).
- Injection: `sql/tests/inject/inject_drop_negatives.sql`.
- Generated, never edited: `sql/_rendered/classified_view.sql`,
  `sql/_rendered/fixture_classified_view.sql`, `sql/_rendered/tests/*.sql`,
  `sql/_rendered/inject/*.sql`.

Evals, 17 files in `sql/evals/`: `anchor_public_2018_window.sql`, `bronze_total.sql`,
`bronze_year_2018.sql`, `bronze_year_2019.sql`, `bronze_year_2020.sql`, `bronze_year_2021.sql`,
`bronze_year_2022.sql`, `counter_missing_dropoff.sql`, `counter_negative_fare.sql`,
`counter_null_fare.sql`, `counter_null_zone.sql`, `counter_out_of_range_timestamp.sql`,
`counter_unknown_zone_bucket.sql`, `counter_zero_distance.sql`, `identity.sql`, `rejects_sum.sql`,
`silver_total.sql`.

Evidence, by exact path — the allowlist, so an unlisted capture is a finding, not a surprise.
Current: `docs/evidence/m01-final-gate.txt` (the capture that counts, 198 lines, `GATE_EXIT=0`),
`docs/evidence/sql-manifest.txt`, `docs/evidence/m01-inject-drop-negatives.txt`,
`docs/evidence/m01-inject-no-tests.txt`, `docs/evidence/m01-inject-marker-data.txt`,
`docs/evidence/m01-inject-missing-cap.txt`, `docs/evidence/m01-guard-attack.txt`.
Superseded, kept as history and labelled as such: `docs/evidence/m01-gate.txt` (16-eval, header
reads `SUPERSEDED`), `docs/evidence/m01-final-gate-pregate.txt` (25 executions, 35 SQL files,
manifest `27bc19ed0e1b5111`), `docs/evidence/m01-gate-norecompute.txt` (a no-recompute run taken
when the ceiling could not pay for a recompute).

Scripts: `scripts/setup.ps1`, `scripts/bq.ps1`, `scripts/build.ps1`, `scripts/gate.ps1`,
`scripts/guard-attack.ps1`.

## Acceptance contract — M-01 (checkpoint)

```powershell
./scripts/setup.ps1 -Phase project                # expected FAIL at billing link while the account is at 5/5
./scripts/setup.ps1 -Phase dataset                # exit 0; four datasets, US
./scripts/build.ps1 -Phase bronze,silver          # exit 0; runs the rule-table pass the counters were frozen from
./scripts/gate.ps1 -Phase foundation -Recompute   # exit 0
```

`build.ps1` does not choose the expected numbers: it prints the rule-table pass, and
`evals/cases.psd1` holds the values frozen from that pass. The writer is not the judge.

The gate prints real numbers, never the word `<frozen>`:

```
bronze_total 279279726 OK
per_year 2018..2022 OK (5/5)
silver_total 272085511 OK          <- whatever the build froze, printed
counter reject_out_of_range_timestamp 677385 OK
counter reject_missing_dropoff 0 OK
counter reject_unknown_zone_bucket 3527294 OK
counter reject_null_zone 1741 OK
counter reject_negative_fare 679368 OK
counter reject_null_fare 0 OK
counter reject_zero_distance 2308427 OK
independent counters 7/7 agree OK
identity bronze = silver + rejects OK
discovery OK - 8 tests set-equal both ways, 17 evals set-equal
provenance OK - 27 executions, each proved by path, body hash, marker, clock and cap
fixture conservation: 15 rows, no loss, no duplication
anchor public 2018 window 1282 outside the UTC year OK
tests 8/8 evals 17/17 - PASS
```

Frozen values come from the rule-table pass in S7 and are immutable without a recorded spec
change. Negative: `-Inject drop-negatives` → exit 1. Evidence: `git write-tree`,
`git diff --cached --stat`, gate stdout quoted into `HISTORY.md`.
Holdout: reviewer runs one ad-hoc query through `bq.ps1`.
M-01 does not complete `data-foundation`; the map row stays `next` until M-02.

## Reject rules — first match wins

`taxi_zone_geom` holds ids 1–263 only (verified 2026-11-21), so rule 3 precedes rule 4.

1. `reject_out_of_range_timestamp`; 2. `reject_missing_dropoff`; 3. `reject_unknown_zone_bucket`
(264/265); 4. `reject_null_zone`; 5. `reject_negative_fare`; 6. `reject_null_fare`;
7. `reject_zero_distance` — predicates as in `SPEC-data-foundation.md`.

Fixture, 15 rows: 7 single-rule, 2 valid, 3 boundary, 3 precedence pairs — the boundary rows sit at
exactly 6 h (accepted), 6 h + 1 µs and 6 h + 1 s (both rejected); the precedence pairs are `1>2`
out-of-range pickup with NULL dropoff, `3>4` zone `264` (also absent from the dimension), `5>6`
negative fare with NULL total.
Date/hour derive from `pickup_datetime` in `America/New_York`; expressions executed 2026-11-21.
The timestamp rule compares MICROSECOND against `21600000000`, not SECOND: SECOND truncated the
fraction, so 6 h 00 m 00.5 s read as 21600 and passed (D27).

## Budget

| Run | Scan | Cap |
|---|---|---|
| Silver build, one pass (`silver_build.sql`) | **18,694 MiB measured 2026-11-24** | 60 GiB |
| Gate `-Recompute`, one live pass over the view | **18,330 MiB measured 2026-11-24** | 30 GiB |
| Tests, evals, prints, inject, ad-hoc | ≤ 177 MiB each | 1–2 GiB |
| **M-01 total** | **273.19 GiB measured, under Daniel's one-time 300 GiB (D26)** | — |

These are two different jobs and must not be conflated: the build bills **18,694 MiB**, the gate's
recompute bills **18,330 MiB**. A 250 GiB default cannot pay for both in one month, which is why the
last cycle ran under the one-time override (D26) and why nothing runs now.

The earlier `~35 GiB` figure was wrong twice over: the five shards store 50.57 GiB, but the build
reads 18.25 GiB of it because column pruning drops the columns the rules do not touch (D11). The
build cannot materialise the full classified projection at all: 158.8 B/row = 41.3 GiB, and the
free tier refuses even a temporary copy (D10). `bench.classification` holds the verdict column.

Storage in M-01: `bench.classification` 0.20 GiB projected, `bench.rule_fixture` and the two gold
tables are small; the 8 GiB guard is not exercised here — the check stays assigned to M-02's S12.

## Not in this slice

Gold marts, gold tests, benchmark, Data Studio specs, ERD, evals to 20, final evidence
(`tasks/plan-m02.md`, NOT APPROVED). Also out: green/FHV, GCS, Python, BigQuery ML, dashboards
03–05, any commit, push or deploy.

## Decisions for `docs/decisions.md`

Layer lives in the dataset. `reject_summary` will sit in `gold`. Range 2018–2022; 2023 is empty.
Exact bronze count 279,279,726. Command surface is `setup.ps1`, `bq.ps1`, `build.ps1`, `gate.ps1`
(the spec listed three; `build.ps1` is added). Account-wide free-tier usage is not observable
without billing export; the 250 GiB project ceiling is the control.
