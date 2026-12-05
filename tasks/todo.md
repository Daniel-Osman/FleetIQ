# Ledger - M-01 closed, M-02a built and gated

Rules: tick a task only on output quoted here, in `NOW.md` or in `HISTORY.md`. One task in flight.
Unticked rows keep their verify command and files so work resumes from this table.

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| S1 | Repo spine, specs, ledger, gate record | specs present, links resolve, Sol `blocked` recorded | `Get-ChildItem docs/specs -Name` | `README.md`, `AGENTS.md`, `NOW.md`, `HISTORY.md`, `tasks/todo.md`, `docs/specs/*`, `docs/decisions.md` | done — listing quoted in `NOW.md` |
| S2 | Project + billing link | ACTIVE, `billingEnabled: true` | `gcloud billing projects describe fleetiq-analytics-2026` | `scripts/setup.ps1`, `docs/runbook.md` | done — `billingEnabled: true`, account `billingAccounts/012264-93D14B-CC1204`, after the 2026-11-26 slot swap (D29). `careful-form-434619-a3` unlinked, not deleted; account back at 5/5; four datasets still answer |
| S2b | Enable `bigquery.googleapis.com` | API listed enabled | `gcloud services list --enabled --project fleetiq-analytics-2026` | `scripts/setup.ps1`, `docs/runbook.md` | done — `bigquery.googleapis.com` and `billingbudgets.googleapis.com` listed enabled (runbook) |
| S2c | Usage readback attempt | output pasted, no `bq` call | `gcloud billing accounts describe 012264-93D14B-CC1204` | `docs/runbook.md`, `docs/decisions.md` | done — account describe pasted; it carries no usage figure. Account-wide bytes need billing export (runbook) |
| S3 | Budget `fleetiq-guard` | filter, 5 USD, 3 thresholds, route read back | `gcloud billing budgets list --billing-account 012264-93D14B-CC1204` | `scripts/setup.ps1`, `sql/00_setup/budget.json`, `docs/runbook.md` | done — `fleetiq-guard` created 2026-11-26 (D31): 5 USD, `MONTH`, filter `projects/827696433055`, thresholds 0.5 and 1.0 current-spend plus 1.0 forecasted, read back from `gcloud billing budgets list`. The account-scoped `fleetiq-guard-account` is unchanged. `sql/00_setup/budget.json` was never produced; `setup.ps1` creates the budget from flags |
| S4 | `scripts/bq.ps1` | `SELECT 1` at 0 bytes; 10 MB cap refused; malformed/truncated/unknown-cost/over-budget metadata refuses with zero payload calls; failed job writes a row | `./scripts/bq.ps1 q "SELECT 1"` and `./scripts/guard-attack.ps1` | `scripts/bq.ps1`, `scripts/guard-attack.ps1`, `docs/costs/run-log.csv` | done — `attack malformed-metadata -> exit 2, payload calls 0, ledger rows 1 OK` (and the other five, quoted in `HISTORY.md`); `guard self-test OK`. The forged-CSV check is retired: the guard no longer reads the CSV (D17) |
| S5 | Four datasets in US | exactly four, location US | `bq show --format=json --project_id=fleetiq-analytics-2026 <dataset>` | `sql/00_setup/datasets.sql`, `docs/runbook.md` | done — `bronze`, `silver`, `gold`, `bench`, each `location=US` (runbook); D30 cleared the 60-day defaults and every object expiration |
| S6 | Bronze view, five years | per-year equals shard `numRows`; total 279,279,726 | `./scripts/build.ps1 -Phase bronze` | `sql/bronze/bronze_yellow_trips.sql`, `scripts/build.ps1` | done — `test_bronze_total OK`, `test_bronze_per_year OK`, `eval bronze_total` + five year evals OK (2026-11-24) |
| S7 | Silver rules + frozen counters | identity exact; independent pass 7/7; zero counters proved live | `./scripts/build.ps1 -Phase silver` | `sql/silver/*.sql`, `scripts/build.ps1`, `evals/cases.psd1` | done — `identity_holds true`, seven counters frozen, recomputed rule by rule in the gate (2026-11-24) |
| S8 | Non-destructive injection | `-Inject drop-negatives` → exit 1 | `./scripts/gate.ps1 -Inject drop-negatives` | `scripts/gate.ps1`, `sql/tests/inject/inject_drop_negatives.sql` | done — `inject drop-negatives -> identity delta 679368`, exit 1 (2026-11-24) |
| S9 | Tests, evals, gate | `tests 8/8 evals 17/17`, recompute OK | `./scripts/gate.ps1 -Phase foundation -Recompute` | `sql/tests/test_*.sql`, `sql/evals/*.sql`, `evals/{cases,manifest}.psd1`, `scripts/gate.ps1` | done — `tests 8/8 evals 17/17 - PASS`, exit 0, `docs/evidence/m01-final-gate.txt`; final recompute job `fleetiq_20261124_213830_f6d360` billed `18,330.00 MiB` |
| S10 | Spend guard, fail-closed | malformed, truncated, unknown-cost, over-budget and fee-crossing metadata all refuse with no payload call; a failed metadata query refuses; the fee changes the decision and must belong to this project, job and state | `./scripts/bq.ps1 guard` and `./scripts/guard-attack.ps1` | `scripts/bq.ps1`, `scripts/guard-attack.ps1` | done — `guard self-test OK` (17 cases); eleven shim cases, ten refusals with `payload calls 0`, `payload calls 1` on the clean run (D19, D20, D22) |
| S11 | Wrapper provenance | every submitted SQL carries the relative path and the body hash as a first-line marker; ledger gains `sha256`; unknown telemetry is written empty, never 0 | `./scripts/bq.ps1 run sql/tests/test_identity.sql`, then `bq show -j <id>` | `scripts/bq.ps1` | done — header `ts,file,job_id,bytes_processed,bytes_billed,elapsed_ms,cap_bytes,sha256`; marker `-- fleetiq-file:<path> sha256:<hash>`; inline SQL, including the guard's own metadata query, uses the path `inline` (D24) |
| S12 | Discovery set equality | both directions for tests and evals; empty fails; same-count swap fails; order is irrelevant by design | `./scripts/gate.ps1 -Inject no-tests`, `-Inject swap-eval` | `scripts/gate.ps1`, `evals/{cases,manifest}.psd1` | done — `discovery OK - 8 tests set-equal both ways, 17 evals set-equal across case list, manifest and directory`; `inject swap-eval -> gate exit 1` (D21) |
| S13 | Provenance verification | per execution: path, marker, body hash, clock and cap from one `bq show -j`, plus exactly one ledger row per path this run; three ledger attacks each caught by one control; two identical bodies at two paths cannot share a job | `./scripts/gate.ps1 -Phase foundation -Recompute`, `-Inject forge-ledger`, `-Inject dup-body` | `scripts/gate.ps1` | done — `provenance OK - 27 executions, each proved by path, body hash, marker, clock and cap`; `provenance attack caught all three, and the honest row passed`, exit 1; `inject dup-body B on A's job -> refused: ... ran 'sql/_rendered/inject/same_a.sql', not '.../same_b.sql'`, exit 1 (D19, D24) |
| S14 | Fixture row conservation | a dropped row and a repeated row both fail; 0 rows only when nothing is lost or duplicated | `./scripts/gate.ps1 -Inject fixture-loss` | `sql/tests/test_fixture_rules.sql` | done — `inject fixture-loss -> 1 offending row(s): caught`, `inject fixture-duplicate -> 1 offending row(s): caught` (D23) |
| S15 | Records reconciled | no stale ceiling, no vacuous acceptance check, no unproven "fixed" claim | `rg -n '150 ?GiB\|forged' tasks/plan.md README.md AGENTS.md` | `tasks/plan.md`, `tasks/todo.md`, `docs/runbook.md`, `docs/decisions.md`, `NOW.md`, `HISTORY.md`, `README.md`, `AGENTS.md` | done — ceiling is 250 GiB at every live site (D11); the forged-CSV check is marked retired; `HISTORY.md` carries a per-finding table with quoted output |
| S16 | Round 3 + audit | path-bound provenance, fee attribution, no impossible quotes, one independent eval, failure-branch attack, two-way per-year test, `bytes_processed` filled | `./scripts/gate.ps1 -Phase foundation -Recompute`, `./scripts/guard-attack.ps1` | `scripts/bq.ps1`, `scripts/gate.ps1`, `scripts/guard-attack.ps1`, `sql/tests/test_bronze_per_year.sql`, `sql/evals/anchor_public_2018_window.sql`, `evals/*.psd1`, `docs/runbook.md` | done — `tests 8/8 evals 17/17 - PASS` (`docs/evidence/m01-gate.txt`); `dup-body` exit 1; ten guard refusals `payload calls 0`; anchor `1282` at `785.00 MiB` (D24) |

## Evidence record — M-01

```
M-01 — PASS     (2026-11-24, signed)
Verdict: M-01 PASS — GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-11-24.
Door: two-way for the sandbox checkpoint. Billing was linked on 2026-11-26 after this signoff
  (D29); publish is not authorized; M-02 is not authorized. Nothing was committed, pushed or published.
Final manifest: 821a323823440a55, over 4 scripts and 36 SQL files, hashed at gate start and at
  gate end (`stack OK - 4 script(s) and 36 SQL file(s) unchanged from start to end`).
Final recompute job: fleetiq_20261124_213830_f6d360, billed 18,330.00 MiB, cap 30 GiB,
  processed 19,219,590,154 bytes.
Final spend: 273.19 GiB, under Daniel's one-time 300 GiB (D26); the 250 GiB default is back, so
  every job refuses until the month rolls over.
Reviewer LOW findings, both non-blocking, both closed in this record:
  1 the plan's evidence allowlist did not name every capture on disk - docs/evidence/m01-gate.txt,
    m01-final-gate-pregate.txt and m01-gate-norecompute.txt are now listed there as superseded.
  2 docs/evidence/m01-gate.txt still called itself the final gate - its line 1 now reads
    SUPERSEDED and names m01-final-gate.txt as the capture that counts.
Acceptance: quoted from tasks/plan.md, "Acceptance contract - M-01 (checkpoint)":
  ./scripts/setup.ps1 -Phase dataset -> exit 0
  ./scripts/build.ps1 -Phase bronze,silver -> exit 0
  ./scripts/gate.ps1 -Phase foundation -Recompute -> exit 0
  S2's billing link was NOT met at signoff (account at 5/5); it was met on 2026-11-26 by the D29
  slot swap, after this gate.
Intent: none on file (no intent.md at the project root); reviewed against the criteria only.
Changed: scripts/bq.ps1, scripts/gate.ps1, scripts/guard-attack.ps1, scripts/build.ps1,
  sql/tests/test_bronze_per_year.sql, sql/evals/anchor_public_2018_window.sql, evals/cases.psd1,
  evals/manifest.psd1, docs/runbook.md, docs/decisions.md, tasks/plan.md, README.md, AGENTS.md,
  NOW.md, HISTORY.md, tasks/todo.md. Not staged, not committed.
Gates: ./scripts/gate.ps1 -Phase foundation -Recompute -> exit 0
  (docs/evidence/m01-final-gate.txt, 198 lines, last line GATE_EXIT=0; 27 executions;
  36 SQL files; manifest 821a323823440a55;
  `stack OK - 4 script(s) and 36 SQL file(s) unchanged from start to end`;
  `tests 8/8 evals 17/17 - PASS`)
  ./scripts/gate.ps1 -Inject drop-negatives -> exit 1 (docs/evidence/m01-inject-drop-negatives.txt)
  ./scripts/gate.ps1 -Inject no-tests -> exit 1 (docs/evidence/m01-inject-no-tests.txt)
  ./scripts/gate.ps1 -Inject marker-data -> exit 1 (docs/evidence/m01-inject-marker-data.txt)
  ./scripts/gate.ps1 -Inject missing-cap -> exit 1 (docs/evidence/m01-inject-missing-cap.txt)
  ./scripts/guard-attack.ps1 -> exit 0 (docs/evidence/m01-guard-attack.txt)
Five evidence files: m01-final-gate.txt, m01-inject-drop-negatives.txt, m01-inject-no-tests.txt,
  m01-inject-marker-data.txt, m01-inject-missing-cap.txt. The guard suite capture, the SQL manifest
  and the superseded pre-gate run (m01-final-gate-pregate.txt) also exist and are not counted here.
Behavior: 8 SQL tests (0 rows = pass) + 17 evals through the real BigQuery surface, final run
  `tests 8/8 evals 17/17 - PASS`. 16 evals are drift checks against our own build outputs; one,
  anchor_public_2018_window, reads the public 2018 shard itself (1282 outside the UTC year).
Boundary holdout, through `bq.ps1` against `bench.fixture_classified`:
  `21600000000,accepted`; `21600000001,reject_out_of_range_timestamp`;
  `21601000000,reject_out_of_range_timestamp`. The microsecond fix moved no real counter.
Negative: drop-negatives -> `identity delta 679368`, exit 1; no-tests -> gate exit 1; dup-body ->
  exit 1 with `ran 'sql/_rendered/inject/same_a.sql', not '.../same_b.sql'`; marker-data -> exit 1
  with `ran '.../data_b.sql', not '.../data_a.sql'` after `decoy text in stored SQL: True`;
  missing-cap -> `carries no cap`, exit 1, payload calls 0; guard attack -> ten refusals at
  `payload calls 0`, including other-project, RUNNING, other-job, NULL billed bytes and a failed
  metadata query.
Holdout: zone_dim 263 rows / 260 distinct ids; 103 x3, 56 x2; zero duplicate keys after projection — independently verified 2026-11-24.
Review: plan gate `blocked` (no CLEAR at either tier, provider usage limit) - unchanged, not waived.
  Milestone review `helm/shipwright-reviewer` (GPT-6.2 Sol) FAIL x3, then **PASS** on 2026-11-24;
  the verdict and the evidence it rests on are quoted in HISTORY.md.
Open: S2 billing link met on 2026-11-26 (D29), after this record; S3 project-scoped budget is now
  retryable but not created, so sql/00_setup/budget.json is absent; month-to-date 273.19 GiB against
  the one-time 300 GiB, and with the 250 GiB default back every job refuses until the month rolls over.
```

## Still failing or unproven

- **S2 acceptance is now met**: the 2026-11-26 slot swap linked `fleetiq-analytics-2026` with
  `billingEnabled: true` (D29). It was open at signoff, not at this record.
- **S3 is partial**: the budget that exists is account-scoped (`fleetiq-guard-account`), not
  project-scoped, and `sql/00_setup/budget.json` does not exist. The project is now linked (D29), so
  the create may be retryable; it has not been retried.
- **Plan gate `blocked`**: no CLEAR at either tier. Revision 4 of the corrective plan was final by
  Helm's steer; the escalation reviewer then hit a provider usage limit. Not waived.
- A second `-Recompute` within 24 hours can answer from cache. The recorded run,
  `fleetiq_20261124_213830_f6d360`, billed `18,330.00 MiB` with `-NoCache`.
- No commit, push or publish. M-01 is signed off by the reviewer, not by this session; the plan gate
  stays `blocked`.

## Review

- Round 1 plan reviews: REVISE ×3 (default tier), REVISE ×3 (Sol), then `ChatGPT usage limit
  reached` → `blocked`. No CLEAR at either tier.
- Milestone round 1: `helm/shipwright-reviewer` (GPT-6.2 Sol) returned **FAIL** on 2026-11-24 —
  five findings (gate could pass empty, guard undercounted, zero-counter proof, `-Phase` binding,
  evidence drift). All five fixed and quoted in `HISTORY.md`.
- Milestone round 2: the same reviewer returned **FAIL** again — five more findings, theme
  provenance (a job id is not proof of execution; discovery failed open; the guard overcounted and
  could read empty as zero; the fixture could pass while rows vanished; evidence drift). All five
  fixed; the per-finding table with quoted output is in `HISTORY.md`.
- Corrective plan: revision 4 final. Both HIGH findings on it were defects in the fix and were
  fixed; nothing deferred (`docs/decisions.md`, "Plan-review triage").
- Milestone PASS: **signed by `helm/shipwright-reviewer` (GPT-6.2 Sol) on 2026-11-24.** Door at
  signoff: two-way for the sandbox checkpoint - reversible, no publish. Billing was linked later
  (D29); publish and M-02 remain unauthorized.

## Ledger - M-02a (gold marts)

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| A1 | Admission gate before any CTAS | self-test 16/16; refuses when a table list cannot be read | `./scripts/preflight.ps1 -SelfTest` | `scripts/preflight.ps1`, `scripts/build.ps1` | done - 16/16 OK; live inventory `185,528,122` B; refusal paths proved |
| A2 | Four gold marts | 260 / 1797 / 402813 / 42173; owned storage under 8 GiB | `./scripts/build.ps1 -Phase gold` | `sql/gold/*.sql` | done - `BUILD_EXIT=0` 2026-11-26; three CTAS `18,330.00 MiB` each; owned `220,780,820` B |
| A3 | Six gold tests and the oracle | each returns 0 rows; oracle matches both grains both ways | `./scripts/gate.ps1` | `sql/tests/test_gold_*.sql` | done - `test_gold_oracle OK`; fresh cache-off scan `18,344.00 MiB` at 25 GiB cap, 0 rows |
| A4 | M7 injection | both reconciles red, copy dropped, unknown inject exits 2 | `./scripts/gate.ps1 -Inject gold-drop-zone` | `sql/tests/inject/inject_gold_drop_zone.sql` | done - 402812 vs 402813, 906-trip shortfall, exit 1; temp table counted 0 against two witness tables, `bq show` exit 2 |
| A5 | Four gold evals | 21 cases, set-equal both ways | `./scripts/gate.ps1` | `sql/evals/gold_*.sql`, `evals/{cases,manifest}.psd1` | done - `eval gold_* OK` x4; 21 set-equal |
| A6 | Model docs | parity with live schema both ways | `bq show --schema` against `docs/model/dictionary.md` | `docs/model/erd.md`, `docs/model/dictionary.md` | done - 5/9/8/7 fields match |
| A7 | Full gate | `tests 14/14 evals 21/21`, exit 0, manifest re-frozen | `./scripts/gate.ps1` | `docs/evidence/m02a-final-gate.txt` | done - witness fix re-ran green: 229 lines, `GATE_EXIT=0`, `tests 14/14 evals 21/21 - PASS`, manifest re-frozen at 6d2fce7e9caad0ae after the round-3 witness fix; a separate session re-ran it as `docs/evidence/m02a-independent-gate.txt`, 229 lines, `GATE_EXIT=0`, same digest |
| A8 | Reviewer verdict | fresh context, explicit verdict and door | - | `NOW.md`, `HISTORY.md` | unproven - independent gate and injection match the author's, no defect found; reviewer withholds PASS because it cannot execute; closed by Daniel 2026-12-04 as UNPROVEN, no defect |

## Ledger - M-02b (benchmark)

Plan: `tasks/plan-m02b.md`, revision 2 after `plan-reviewer-sol` REVISE (2026-12-04). **Status:
APPROVED 2026-12-04 (D36).** Daniel approved revision 2 and granted both authorisations: the `bq.ps1`
change, and the start from M-02a's UNPROVEN close rather than a PASS. Allowance 2 GiB billed with a
256 MiB cleanup reserve held back before the twin; criterion 6 is partial by decision. B1 is the
first task to run. Every row below stays `planned` until its own gate passes; acceptance and verify
are what the plan claims, not what has run.

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| B1 | Cap plumbing, then month selection | `-MaxBytes` positive, exclusive with an explicit `-MaxGiB`, legacy callers unchanged; cap cases pass; one well-formed month row at 32 MiB recorded before any other job | `./scripts/bq.ps1 guard`, `./scripts/bench.ps1 -SelfTest` | `scripts/bq.ps1`, `scripts/bench.ps1` | done - `-MaxBytes` built red-then-green (explicit `0` and byte/GiB exclusivity refuse; guard job id prints on both guard lines); live selection `2019-05`, 7,359 rows, job `fleetiq_20261204_031439_075318`, billed 10.00 MiB at cap 33,554,432 B; first attempt failed on reserved word `rows` (job `fleetiq_20261204_031111_9676b5`, billed unknown, charged its 32 MiB cap), captures `docs/evidence/m02b-b1-select.txt` (failed) and `m02b-b1-select-2.txt` (passed) |
| B2 | Admission, then the twin | pre-CTAS inventory + projected twin bytes + `<= 8 GiB` printed; twin created with a 3-hour expiration; row count, schema and lack of partitioning asserted; post-build preflight names it | `./scripts/preflight.ps1`, `./scripts/bench.ps1` | `sql/bench/bench_copy.sql`, `scripts/bench.ps1` | done - second try green: `admission owned=220,780,820 B projected=32,001,965 B headroom=536,870,912 B sum=789,653,697 B <= 8,589,934,592 B`; `twin absent ... -> Not found OK`; build `job fleetiq_20261204_033651_221f59 ok billed 31.00 MiB ... cap 268,435,456 B`; `twin rows gold=402,813 twin=402,813 OK`; `twin schema 8 fields equal (name,type,mode,order) OK`; `twin exp=2026-12-04T04:36:53Z (+3h ...) OK`; `post-build owned=252,782,785 B, twin present numBytes=32,001,965 B OK`. First try refused on `TABLE_STORAGE` Access Denied (job `fleetiq_20261204_032649_6f2de5`, billed unknown, charged its 32 MiB cap), capture `docs/evidence/m02b-b2-twin.txt`; that read is now free `bq show` metadata |
| B3 | Arms A and B, cache off | counts equal each other and the selection; sums non-null and equal; per-arm metadata asserted (cache off, cap, one source table); B's partitions bounded, its bytes strictly below A's | `./scripts/bench.ps1`, `./scripts/bench.ps1 -Attack` | `scripts/bench.ps1`, `sql/_rendered/bench/` | done - second try green, `docs/evidence/m02b-b3-arms-2.txt`: `selection 2019-05 7359 rows 2019-05-01..2019-05-31 job=fleetiq_20261204_031439_075318 OK`; `arm A processed=9,667,512 B billed=10,485,760 B slots=45 partitions=0 table=fleetiq-analytics-2026.bench.zone_daily_unpartitioned`; `arm B processed=176,616 B billed=10,485,760 B slots=126 partitions=31 table=fleetiq-analytics-2026.gold.zone_daily`; `arms agree rows=7359 fare=100750731.24 OK`; `pruning partitions=31 <= 31 OK, bytes < arm A OK`; `slice committed 215 MiB from docs/costs/run-log.csv`. First try refused after arm A ran as job `fleetiq_20261204_040923_bc179c` (30 MiB spent): `referencedTables` entries are objects and the code compared one as text, capture `docs/evidence/m02b-b3-arms.txt` |
| B4 | Refusal probe and plumbing proof | exit 1 at exactly 1,048,576 bytes; job id quoted; cap and cap-refusal text in the job, not a guard refusal | `./scripts/bench.ps1`, `./scripts/bench.ps1 -Attack` | `scripts/bq.ps1`, `scripts/bench.ps1` | done - green probe `refusal exit=1 cap=1048576 job=fleetiq_20261204_043759_eab54f OK`; the job's JSON carries `maximumBytesBilled: 1048576`, `state DONE`, `reason bytesBilledLimitExceeded`, message `Query exceeded limit for bytes billed: 1048576. 10485760 or higher required.`, and no `totalBytesBilled`. It is charged its 1 MiB cap and its spend is unverified by Daniel's ruling, so the clean `-Run` withholds PASS by design; `bench attack OK` offline |
| B5 | Drop and absence proofs | `scratch=0 witnesses=2` from a cache-off job; `bq show` prints the exact not-found text; pass line echoes the probe; spend `<= 2048 MiB` from read numbers | `./scripts/bench.ps1 *> docs/evidence/m02b-bench.txt` | `scripts/bench.ps1`, `docs/evidence/m02b-bench.txt`, `docs/costs/run-log.csv` | done - `scratch=0 witnesses=2 job=fleetiq_20261204_045039_0ed56c OK`; `bq show: Not found: Table fleetiq-analytics-2026:bench.zone_daily_unpartitioned OK`; twin `exp=2026-12-04T05:46:02Z` quoted before the drop (`job fleetiq_20261204_045014_797514`, billed 0). The twin is absent now. The run ended `spend unverified: billed bytes did not read for 1 job(s): refusal probe (fleetiq_20261204_044938_552c2b)`, exit 2, no `bench PASS`, by Daniel's ruling; capture `docs/evidence/m02b-bench.txt` |
| B6 | Report | arm table (arm, bytes processed, billed, slot ms, result), partial coverage of spec criterion 6, what did not improve | `Get-Content docs/costs/benchmark.md` | `docs/costs/benchmark.md` | done - `docs/costs/benchmark.md` carries the run facts, the arm table (A 9,667,512 B processed / 10,485,760 B billed / 34 slot ms; B 176,616 B / 10,485,760 B / 158), the 54.7x processed-bytes claim with equal rows and fare, the equal-bill and slot-ms caveats, the partial coverage of criterion 6 (no `zone_id` clustering, pre-aggregated to M3), the PASS-withheld ruling and the 719 MiB spend. `verify` reads the report |

## Ledger - M-02c (Looker specs)

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| C1 | Executive command center spec | six charts; decision rows 1-6; acceptance as `V0-V4` in `tasks/plan-m02c.md` | `V0-V4` block from `tasks/plan-m02c.md` run verbatim -> `two docs exactly OK` / `headings 1-6 x2 OK` / `labels 6x6 OK` / `per-mart field parity and filter columns OK` / `product x1, canvas sentence x1 OK`, exit 0; `git status --porcelain -uall docs/looker/` -> exactly `01-executive-command-center.md` and `02-geographic-demand-intelligence.md`, nothing else; `git diff --check` -> exit 0 | `docs/looker/01-executive-command-center.md`, `tasks/plan-m02c.md` | done — 108 lines, six charts, decision rows 1-6 of `SPEC-executive-command-center.md` |
| C2 | Geographic demand intelligence spec | six charts; decision rows 1-6; acceptance as `V0-V4` in `tasks/plan-m02c.md` | `V0-V4` block from `tasks/plan-m02c.md` run verbatim -> `two docs exactly OK` / `headings 1-6 x2 OK` / `labels 6x6 OK` / `per-mart field parity and filter columns OK` / `product x1, canvas sentence x1 OK`, exit 0; `git status --porcelain -uall docs/looker/` -> exactly `01-executive-command-center.md` and `02-geographic-demand-intelligence.md`, nothing else; `git diff --check` -> exit 0 | `docs/looker/02-geographic-demand-intelligence.md`, `tasks/plan-m02c.md` | done — 123 lines, six charts, decision rows 1-6 of `SPEC-geographic-demand-intelligence.md` |

## Evidence record — M-02c

M-02c — PASS     (2026-12-04)
Verdict: PASS - helm/shipwright-reviewer-flash (DeepSeek V4.1 Flash), 2026-12-04
Acceptance: six charts per spec; decision rows 1-6 of each spec.
Plan round: 2 plan reviews, both REVISE; Daniel then approved the named fixes and the docs with no third review
Changed: `docs/looker/01-executive-command-center.md`, `docs/looker/02-geographic-demand-intelligence.md` | Tree: HEAD `07f675e14953aa72722f3521b58b1885437b7444`, `git write-tree` `90918cf65513d1315a0f8bfd5c8bd7fde0da939d` — the two docs under `docs/looker/` are untracked, so that tree does not contain them and the verdict rests on the working-tree files
Gates: `V0-V4` block from `tasks/plan-m02c.md` run verbatim -> `two docs exactly OK` / `headings 1-6 x2 OK` / `labels 6x6 OK` / `per-mart field parity and filter columns OK` / `product x1, canvas sentence x1 OK`, exit 0; `git status --porcelain -uall docs/looker/` -> exactly `01-executive-command-center.md` and `02-geographic-demand-intelligence.md`, nothing else; `git diff --check` -> exit 0
Holdout: extracted all twelve `Decision answered` cells and required each quote to appear verbatim in its spec's "Decisions it must answer" table -> 12/12 `IN SPEC`
Review: helm/shipwright-reviewer-flash - round 1 REVISE with 2 findings, both closed; confirming round PASS
Spend: nil - no bq query or job in the slice
Open: Canvas UNVERIFIED in both docs; no report was built, connected, published or shared. M-02a remains **UNPROVEN, no defect**; `bench PASS` withheld by D37.
Deviation: doc 02 chart 6 is a `zone_id`-filtered two-series line chart with an unfiltered city baseline blended in at canvas time, rather than the per-zone small multiples named in `tasks/plan-m02c.md:60,142`. It stays within spec row 6, which offers "small multiples / filter by zone". The partner's judgment is that the plan text stays as written so the reason for the change stays traceable; record the deviation here instead of editing the plan.
Door: two-way, docs-only — additions to a spec set, no code, SQL, job, or spend; this slice cannot itself prove a Data Studio canvas can render chart 6's blended second source or the bubble map, nor that the live page still calls the product Data Studio

**M-02b closed 2026-12-04** — shipwright-reviewer (GPT-6.2 Sol) PASS on the measurement record, door
two-way; bench PASS withheld on the probe's 1 MiB unread bill (D37). Reviewer's holdout verbatim:
`Holdout: The offline wrapper rejected a byte cap one above Int64.MaxValue with exit 1 before submitting a job.`
Residual: the drop and not-found proofs establish absence at capture time; absence was re-checked
afterwards as a free metadata read on 2026-12-04 with `scripts/preflight.ps1` (`owned
220,780,820 B`) and `bq show` (`not found`). No capture file was written for that re-check, so it
stands as a stated check, not evidence.
## Ledger - M-03 (Portfolio case study)

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| P1 | Build the page | one self-contained `site/index.html` - inline CSS, JS and data, no CDN, opens from disk; `site/data/exec.json` from one capped query; sums reconcile to the frozen counters | rendered sums in the DOM; 1,797 rows; `sha256(sql/exports/exec_daily_extract.sql)` equals the run-log sha256 | `site/index.html`, `site/data/exec.json` | done - 103,747 B at first build, 104,675 B after review fixes |
| P2 | Provenance | the extract query is reviewable and its hash matches the run-log row that produced the data | `sha256` (UTF-8, trimmed) equals the `sha256` column for job `fleetiq_20261205_084103_d40edf` | `sql/exports/exec_daily_extract.sql` | done - 119 B, hash `82824ec4e751...` |
| P3 | Independent review | an independent reviewer PASSes the final tree, or every finding is closed and the closure confirmed | `helm/shipwright-reviewer` | `site/index.html` | round 1 FAIL, 9 findings, all closed; round 2 FAIL on headline arithmetic, corrected; scoped confirmation PASS; no third full pass |
| P4 | Record the route change | D38 and the three `Canvas:` lines state the abandonment and the delivery; NOW points at the artifact | `rg -n D38 docs/`; `rg -n "Canvas:" docs/looker/` | `docs/decisions.md`, `docs/looker/01-executive-command-center.md`, `docs/looker/02-geographic-demand-intelligence.md`, `docs/looker/01-build-sheet.md`, `tasks/plan-m02c.md` | done |

## Evidence record - M-03

M-03 - PASS     (2026-12-05)
Verdict: PASS - helm/shipwright-reviewer (GPT-6.2 Sol), 2026-12-05; scoped confirmation of the corrections on the final tree, after two FAIL rounds
Acceptance: a self-contained case study page whose every figure reconciles to `evals/cases.psd1`, reviewed by an independent reader, with the abandoned Data Studio route recorded in D38
Plan round: no plan gate - a bounded artifact, docs and one static page, no risk path, no data-model, money or permission surface
Changed: `site/index.html` (new, 104,675 B), `site/data/exec.json` (new, 77,152 B, 1,797 rows), `sql/exports/exec_daily_extract.sql` (new, 119 B), `docs/costs/run-log.csv` (+4 rows), `docs/decisions.md` (+D38), the two `docs/looker/` spec docs and `01-build-sheet.md` canvas lines, `tasks/plan-m02c.md` (+1 superseded marker)
Tree: HEAD `b512f695398322d1121dbaca172b037e70d61fbf`; `site/index.html` sha256 `2191cbf3483508d983ed85b810afa5657db2d6f490a2bccf5edb0582e9c13978` - untracked, so that tree does not contain it and the verdict rests on the working-tree files
Gates: playwright 1.65.2 headless at 1440x900 and 390x844 -> console 0 messages / 0 page errors at both widths; chart marks non-zero (volume 2 paths + 1 marker, seasonality 5 paths, weekday 7 rects); seasonality vertices 12/12/12/12/11; label overlaps chart-volume=0 chart-seasonality=0 chart-weekday=0; 390 px scrollWidth 390 == innerWidth 390, 0 offenders; rendered trips 272,085,511 and gross_total 4,991,498,321.60 match `evals/cases.psd1`; $18.35 per trip; bounds 2017-12-31..2022-12-01; peak 9 Mar 2018 364,897; pandemic trough 12 Apr 2020 4,218; Nov 2019 223,934 / Nov 2022 103,771 / 46% of the Nov 2019 level; weekday 113,289-172,659; sha256(`sql/exports/exec_daily_extract.sql`) `82824ec4e751c7bc18a2b8c76b52b646d5acd6ee36a5c924f4b6c06e2788d8eb` == the run-log sha256 for job `fleetiq_20261205_084103_d40edf`; `git diff --check` exit 0
Holdout: independently grouped the extract by month and compared the peaks with the rendered SVG and caption -> 2019 peaks at vertex 3 (March, 7,721,790 trips); 2021 peaks at vertex 11 (November, 3,382,218 trips); both match the caption at both widths. Round 1's holdout FAILED and the claim it broke was removed: "January is the quiet month" was disproved (August is 2019's lowest month, 5,935,150 trips), and the caption now states only the per-year peaks
Review: helm/shipwright-reviewer (GPT-6.2 Sol) - round 1 FAIL with 9 findings (2 high, 4 medium, 3 low), all closed; round 2 FAIL on headline arithmetic ("46% below" for a figure that is 46.3% OF the 2019 level), corrected to "recovered only to 46% of their November 2019 volume"; scoped confirmation PASS, no third full pass
Spend: 10,485,760 B billed by the first execution of the extract query at a 16,777,216 B cap (`fleetiq_20261205_083943_f72c22`); second execution 0 B, a cache hit on the same SQL hash (`fleetiq_20261205_084103_d40edf`)
Open: Data Studio canvas abandoned (D38) and permanently unbuilt; M-02a remains UNPROVEN with no known defect; `bench PASS` withheld by D37; the page sums accepted trips, not riders; nothing committed, published, deployed or shared
Door: two-way - local files only, no publish, no spend beyond the cached extract, nothing external depends on it
