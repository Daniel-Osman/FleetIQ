# FleetIQ

Enterprise-style data intelligence over NYC TLC yellow taxi trips, 2018–2022 (279,279,726 rows)
in BigQuery. Bronze views over the public tables, silver validation with counted rejects, gold
marts, SQL tests, and a Data Studio report whose charts each answer one stated business decision.

Status: **M-01 checkpoint** — foundation only. Gold marts, benchmark and the report spec are
planned in `tasks/plan-m02.md` and are not built.

## Reproduce

```powershell
./scripts/setup.ps1 -Phase dataset      # bronze, silver, gold, bench
./scripts/build.ps1 -Phase bronze,silver
./scripts/gate.ps1 -Phase foundation -Recompute
```

`setup.ps1 -Phase project` was expected to fail at the billing link while the account was at 5/5. On 2026-11-26 the slot was swapped: `careful-form-434619-a3` was unlinked, then `fleetiq-analytics-2026` was linked (D29). The project is no longer in the sandbox; DML and table persistence follow billing rules, and use above the free tier can bill. The three commands above are still the reproduce route. A project-scoped budget is now possible but has not been created, so `sql/00_setup/budget.json` remains absent; the account-level `fleetiq-guard-account` remains.
The 60-day sandbox defaults were cleared on 2026-11-26 (D30): all four datasets and all eight live objects now report no expiration.

Every query goes through `scripts/bq.ps1`, which sets `--maximum_bytes_billed`, stamps the submitted
SQL with the file's relative path and SHA-256 as `-- fleetiq-file:<path> sha256:<hash>` so a job
can be proved to have run that file and not an identical file elsewhere, records the job in
`docs/costs/run-log.csv`, and refuses a job that would push the project past 250 GiB this month -
counting each billed byte once by excluding `SCRIPT` rollup rows.

## Layout

```
sql/bronze   views over the public tables, one literal source_year per shard
sql/silver   the seven reject rules, the cleaned view, the counter summary
sql/gold     empty in M-01; marts land in M-02
sql/tests    assertions: 0 rows = pass
evals        frozen expected values
docs         specs, decisions, runbook, spec-derived notes
```

## Numbers

| Thing | Value |
|---|---|
| Bronze rows | 279,279,726 |
| Silver rows | see `HISTORY.md`, frozen in `evals/cases.psd1` |
| Rejects | seven counters, see `HISTORY.md` |
| Owned storage | `bench.classification` only, 0.20 GiB; the rest are views or tiny tables |

## Live objects

Eight objects in `fleetiq-analytics-2026`, all `location=US`:

| Object | Kind |
|---|---|
| `bronze.yellow_trips_all` | view over the five public 2018–2022 shards |
| `silver.yellow_trips_classified` | view: the seven rules, rendered from `silver_classify_body.sql` |
| `silver.yellow_trips_clean` | view over `silver.yellow_trips_classified` |
| `gold.reject_summary` | table: rows rejected per rule |
| `gold.build_facts` | table: bronze, silver and identity figures |
| `bench.classification` | table: one pass of verdicts, 0.20 GiB |
| `bench.rule_fixture` | table: 15 synthetic rows for the rules |
| `bench.fixture_classified` | view: the same rule definition over the fixture |

Everything else in `bench.` is temporary and dropped by its injection.

Source: `bigquery-public-data.new_york_taxi_trips`. `tlc_yellow_trips_2023` exists and is empty,
so the range stops at 2022.

No push, publish or deploy. The repo has two pre-existing commits, `24227f1` and `e5a5ae2`; this session made neither.
