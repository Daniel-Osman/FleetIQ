# NOW — FleetIQ

Index: BigQuery/Data Studio platform on NYC TLC trips. **Open: billing quota call.** Next: link a project or stay in the sandbox.

## Status

M-01 (foundation checkpoint) in progress. The repo has zero commits; every file is untracked.
S1 is closed. S2–S6 ran once through the capped wrapper, but their ledger readbacks are not quoted
anywhere. S7 (silver) stopped after the two views: the counter step never ran, so
`evals/cases.psd1` still holds two `TBD` values. **The silver build may be mid-flight** — the last
run-log row is `silver_yellow_trips_clean` at 04:10:14 (+02:00) and nothing follows it. No gate has
ever run.

## Next

- **Open decision — billing quota: the account is at 5/5; link a project or stay in the sandbox. Daniel decides.**
- Then: finish S7 (counters + freeze from the rule-table pass), S8 injection, S9 gate.

## S1–S9 — exactly where it stands

| Step | State | Evidence, or what is missing |
|---|---|---|
| S1 | done | `docs/specs` holds the map plus three specs; both dashboard specs carry `provisional` on line 2; ledger and gate record written; the map's three links resolve |
| S2 | unverified | Jobs ran under `fleetiq-analytics-2026`, which needs a billable project; no `gcloud billing projects describe` output is filed (`docs/runbook.md` absent) |
| S2b | unverified | BigQuery DDL and query jobs succeeded under the project; no `services list --enabled` output filed |
| S2c | not done | `docs/runbook.md` does not exist |
| S3 | unverified | Budget create lives in `scripts/setup.ps1`; no budget readback filed and `sql/00_setup/budget.json` is absent |
| S4 | partial | 5,000,000-byte cap refusal quoted below; no `SELECT 1` row in the log; the forged-149-GiB guard test never ran |
| S5 | partial | `sql/00_setup/datasets.sql` ran ok at 04:08:37 (four schemas, `location = 'US'` in the SQL); `bq ls` readback not filed |
| S6 | partial | Bronze view created 04:09:31; per-year eval values sum to 279,279,726 (shard metadata, not a view query); the two bronze tests ran at 04:09:40 and 04:09:49 but their row output was never quoted or judged |
| S7 | in flight, not done | `silver.yellow_trips_classified` and `silver.yellow_trips_clean` created at 04:10:05 and 04:10:14; `gold.reject_summary`, `bench.independent_counters` and `gold.build_facts` have no log rows; `evals/cases.psd1` still reads `TBD` for `bronze_total` and `rejects_sum` |
| S8 | not done | `scripts/gate.ps1` and `sql/tests/inject/inject_drop_negatives.sql` exist; no injection ever ran |
| S9 | not done | 8 test files and 8 eval cases exist; `gate.ps1` has never run |

## Measured numbers (quoted)

- Bronze rows 279,279,726 = 102,871,376 (2018) + 84,598,433 (2019) + 24,649,081 (2020) +
  30,904,297 (2021) + 36,256,539 (2022) — from shard `numRows`, not through the bronze view.
- `tlc_yellow_trips_2023`: 0 rows, 0 bytes.
- `taxi_zone_geom`: 263 rows, ids 1–263, no 264/265.
- Cap refusal on a real query: `Query exceeded limit for bytes billed: 5000000. 10485760 or higher required.`
- Date/hour expressions execute as expected (`America/New_York`, `DAYOFWEEK`, `TIMESTAMP_DIFF`).
- `gcloud`/`bq` authenticated as danielosman960@gmail.com; billing account `012264-93D14B-CC1204`
  open; Daniel holds `roles/billing.admin` on it (read back 2026-11-21).
- Run log: 6 jobs, 2026-11-21 04:08:37–04:10:14 (+02:00), each cap 1 GiB, `bytes_billed` 0 in every
  row (schema/DDL and views only).

## Exists / missing

- Exists: `README.md`, `AGENTS.md`, `HISTORY.md`, `docs/decisions.md`, `docs/specs/*` (map + 3),
  `docs/screens-src/*`, `docs/costs/run-log.csv`, `scripts/{setup,bq,build,gate}.ps1`,
  `sql/{00_setup,bronze,silver,gold,tests,tests/fixture,tests/inject}/*.sql`, `evals/cases.psd1`,
  `tasks/plan.md`, `tasks/plan-m02.md` (NOT APPROVED), `tasks/todo.md`.
- Missing: `docs/runbook.md` (S2, S2b, S2c, S3 readbacks), `sql/00_setup/budget.json`, any gate
  output, any commit.

## Unverified

Everything S2–S9 except the numbers above. No silver counter is trusted, and no test or eval
outcome is claimed. The silver build is unfinished.

## Gate record

- Plan: `tasks/plan.md` revision 7. Default tier `helm/plan-reviewer` (DeepSeek V4.1 Flash 1017)
  returned REVISE on revision 6 with 4 medium and 3 low findings; every one is closed in revision 7
  and recorded there. No CLEAR exists yet at either tier.
- **blocked — escalation reviewer unavailable.** `helm/plan-reviewer-sol` (GPT-6.2 Sol) returned
  REVISE on revisions 2–4 and then failed on revision 6 with:
  `ChatGPT usage limit reached. Check ChatGPT Settings → Usage for details.`
  A Sol verdict on M-01 revision 6/7 is owed. Recorded as `blocked`, not waived.
- Building proceeds on Helm's explicit steer (2026-11-21: "one revision cycle per finding set,
  then build"), not on a CLEAR. The milestone PASS still requires `helm/shipwright-reviewer`,
  which this session cannot spawn.

## Record

`HISTORY.md` M-01 section is still the empty placeholder `(filled by S1–S9 runs; quoted output only)`.
