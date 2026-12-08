# Ledger - M-01 closed, M-02a built and gated

Rules: tick a task only on output quoted here, in `NOW.md` or in `HISTORY.md`. One task in flight.
Unticked rows keep their verify command and files so work resumes from this table.

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| S1 | Repo spine, specs, ledger, gate record | specs present, links resolve, Sol `blocked` recorded | `Get-ChildItem docs/specs -Name` | `README.md`, `AGENTS.md`, `NOW.md`, `HISTORY.md`, `tasks/todo.md`, `docs/specs/*`, `docs/decisions.md` | done — listing quoted in `NOW.md` |
| S2 | Project + billing link | ACTIVE, `billingEnabled: true` | `gcloud billing projects describe fleetiq-analytics-2026` | `scripts/setup.ps1`, `docs/runbook.md` | done — `billingEnabled: true`, account `billingAccounts/<billing-account-id>`, after the 2026-11-26 slot swap (D29). An empty test project unlinked, not deleted; account back at 5/5; four datasets still answer |
| S2b | Enable `bigquery.googleapis.com` | API listed enabled | `gcloud services list --enabled --project fleetiq-analytics-2026` | `scripts/setup.ps1`, `docs/runbook.md` | done — `bigquery.googleapis.com` and `billingbudgets.googleapis.com` listed enabled (runbook) |
| S2c | Usage readback attempt | output pasted, no `bq` call | `gcloud billing accounts describe <billing-account-id>` | `docs/runbook.md`, `docs/decisions.md` | done — account describe pasted; it carries no usage figure. Account-wide bytes need billing export (runbook) |
| S3 | Budget `fleetiq-guard` | filter, 5 USD, 3 thresholds, route read back | `gcloud billing budgets list --billing-account <billing-account-id>` | `scripts/setup.ps1`, `sql/00_setup/budget.json`, `docs/runbook.md` | done — `fleetiq-guard` created 2026-11-26 (D31): 5 USD, `MONTH`, filter `projects/827696433055`, thresholds 0.5 and 1.0 current-spend plus 1.0 forecasted, read back from `gcloud billing budgets list`. The account-scoped `fleetiq-guard-account` is unchanged. `sql/00_setup/budget.json` was never produced; `setup.ps1` creates the budget from flags |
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

## Ledger - M-04 (predictive demand intelligence)

Plan: `tasks/plan-m04-m05.md`, Arc A. Spec `docs/specs/SPEC-demand-forecast.md`, **revision 3**
after `plan-reviewer-sol` (GPT-6.2 Sol) returned REVISE with six open findings on 2026-12-06; the
mechanical fixes and Daniel's storage ruling are in, and one authorized gate round follows. Frozen holdout 2022-09-09..2022-12-01, 84 days. One task in flight;
every row stays unticked until its own gate output is quoted here.

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| A1 | Forecast spec and plan gate | holdout frozen; MAE, MAPE, MASE, D over its 1,349 lag pairs and the baseline each defined by formula; storage estimate with model bytes held as a reserve, not as zero; spend envelope counting all 23 wrapper calls at the guard's 100 MiB cap with a pre-submission check; Sol verdict recorded verbatim | `rg -n 'Holdout|MAPE|MASE|Spend envelope|4,039,114,752' docs/specs/SPEC-demand-forecast.md` | `docs/specs/SPEC-demand-forecast.md` | accepted with recorded findings - revision 3a: round-3 REVISE findings 1 and 2 fixed, findings 3-6 unmarked (recorded gate-response defect); build proceeds under D39 with no CLEAR |
| A2 | Two ARIMA_PLUS models and `gold.forecast_daily` | storage estimate printed before any CREATE; each model's CREATE_MODEL job quoted from `region-US.INFORMATION_SCHEMA.JOBS` with its stored body byte-identical (whole-body sha256) to the approved file, so any added branch fails; 98 rows, every one `is_modelled = TRUE` | `./scripts/bq.ps1 run sql/gold/gold_forecast_model_eval.sql -MaxBytes 268435456` then the live and daily files at their byte caps | `sql/gold/gold_forecast_model_eval.sql`, `sql/gold/gold_forecast_model_live.sql`, `sql/gold/gold_forecast_daily.sql` | done - eval model `fleetiq_20261206_105736_2cd3d4` (328,896 B processed / 10,485,760 billed / cap 268,435,456) and live model `fleetiq_20261206_105809_7c6ae0` (345,024 / 10,485,760 / 268,435,456) created; both stored bodies hash to their files (`18a6b314...`, `0aeab9cd...`). The 48 MiB refusal `fleetiq_20261206_105843_6dd704` (D37) was superseded: D41 raised only the materialisation cap to 67,108,864 B, and the retry `fleetiq_20261206_110331_40ab6d` created `gold.forecast_daily` at 544,191 B processed / 52,428,800 billed / cap 67,108,864. Table now 98 rows, 8,302 B, `model_job_id` present (both versions). `test_forecast_provenance` green with zero offending rows at `fleetiq_20261206_110513_6093e3` (754,011 / 31,457,280 / cap 67,108,864) |
| A3 | Seasonal-naive baseline | one 84-row lag SQL plus one scalar MAE file, no model in the path; the lag independently recomputed by its own test | `./scripts/bq.ps1 run sql/exports/forecast_baseline_holdout.sql -MaxBytes 50331648` then `sql/evals/forecast_baseline_mae_holdout.sql` at the same cap | `sql/exports/forecast_baseline_holdout.sql`, `sql/evals/forecast_baseline_mae_holdout.sql` | done - 84-row lag payload `fleetiq_20261206_111113_201f9b` (28,752 B processed / 10,485,760 billed / cap 50,331,648) returned header + 84 rows, 2022-09-09..2022-12-01; scalar `fleetiq_20261206_111141_f4d55b` (28,752 / 10,485,760 / cap 50,331,648) returned `11958.690476`, frozen in `evals/cases.psd1`. Path split recorded as a dated correction in the spec: exports/ holds data, evals/ holds the one scalar. The independent recompute (`test_forecast_baseline_lag.sql`) is in A4's file list and is not yet written, so this row rests on the two quoted runs, not on that test |
| A4 | Holdout evaluation and eval cases | 5 new eval cases as 5 scalar files (21 -> 26) and 5 new tests (14 -> 19), all in `evals/manifest.psd1`; metric fixture green; scoring run bound to the verified eval model id (creation job id re-read at submission, no other model referenced); negative proof on a `bench` scratch copy returns rows for a shifted date, a zero actual and a NULL band endpoint, then dropped and absence proved | `./scripts/gate.ps1` | `sql/tests/test_forecast_calendar.sql`, `sql/tests/test_forecast_values.sql`, `sql/tests/test_forecast_baseline_lag.sql`, `sql/tests/test_forecast_metric_fixture.sql`, `sql/tests/test_forecast_provenance.sql`, `sql/evals/forecast_daily_rows.sql`, `sql/evals/forecast_holdout_days.sql`, `sql/evals/forecast_holdout_coverage.sql`, `sql/evals/forecast_band_endpoints.sql`, `sql/evals/forecast_baseline_mae_holdout.sql`, `evals/cases.psd1`, `evals/manifest.psd1`, scratch create `sql/bench/forecast_scratch.sql` -> drop `sql/bench/forecast_scratch_drop.sql` -> absence `bq show`, `docs/costs/run-log.csv`, `docs/costs/forecast.md` | done - 5 tests green, 0 offending rows each: `test_forecast_provenance` `fleetiq_20261206_110513_6093e3`, `test_forecast_baseline_lag` `fleetiq_20261206_111850_25e556`, `test_forecast_metric_fixture` `fleetiq_20261206_111919_d65dad` (D = 364 by hand), `test_forecast_calendar` `fleetiq_20261206_112941_846f16`, `test_forecast_values` `fleetiq_20261206_113004_b50df3`; 4 evals: `forecast_daily_rows` `fleetiq_20261206_112634_262889` = 98, `forecast_holdout_days` `fleetiq_20261206_112659_ed5843` = 84, `forecast_holdout_coverage` `fleetiq_20261206_112724_6e1bd8` = 0, `forecast_band_endpoints` `fleetiq_20261206_112748_f080c1` = 0 (fifth case `forecast_baseline_mae_holdout` frozen in A3 = 11958.690476); negative proof on `bench.forecast_scratch` returned rows for shifted date `..._112231_012c35`, zero actual `..._112300_c45ba4`, NULL endpoint `..._112322_1265b5`, baseline lag `..._112348_e12139`, then dropped `..._112420_8b43e5` and absence proved `..._112454_b4525c` 0 rows; discovery read-only `problems=0` |
| A5 | Forecast extract for the page, not the chart | `site/data/forecast.json` from one capped query; row count 126 (98 exp 1: 84 eval + 14 live, plus 28 exp 2); extract sha256 equals the run-log row for the job that wrote it; metrics are recorded from the score jobs and emitted only when recomputation matches. The chart is C3 (Daniel, 2026-12-06): Arc A does not touch `site/index.html` | `sha256(sql/exports/forecast_extract.sql)` equals the `sha256` column for the read job | `sql/exports/forecast_extract.sql`, `site/data/forecast.json` | done - shipped: `site/data/forecast.json` 44,006 B, 126 rows (84/14/28), from the final run `fleetiq_20261207_090032_68f18f` (18,466,446 processed / 52,428,800 billed / cap 67,108,864), whose run-log sha256 `3b84963aa8358908d1e6912467f734dcc88c6de4222270139eb758ff37a8f59a` equals sha256(UTF8(TrimEnd())) of `sql/exports/forecast_extract.sql` on disk; the file is byte-for-byte the `docs/evidence/forecast-extract-cell.json` cell, sha256 `03c84a51...9b8c`, 44,006 B; after the `--max_rows=10000` fix (D44), the window-bounded `d_exp2` join (308 pairs, `D` 28,408.694805), the recorded-metrics rebuild (score job ids `fleetiq_20261206_132151_2ea011` / `fleetiq_20261206_132256_94c337`), and the frozen-calendar/date gate with training-window exclusion. Page section stays C3 |
| A6 | Cost record and limitations | run-log rows quoted by job id and bytes; limitations paragraph names accepted-pickups-as-demand and the pandemic shape | `rg -n 'fleetiq_2026|accepted pickups' docs/costs/forecast.md` | `docs/costs/forecast.md` | done - `docs/costs/forecast.md` records every A2-A6 job by id and bytes, the model-vs-baseline MAE/MAPE/MASE table, `D = 85,169.510007` over 1,349 pairs, and the limitations paragraph; its verify line (an rg over `fleetiq_2026` and `accepted pickups`) returns the job rows and `These are **accepted pickups, so the forecast is of completed demand**` |
| F1 | Body-hash provenance | each model's stored `CREATE_MODEL` body hashes to its frozen constant (`18a6b314...` eval, `0aeab9cd...` live) and every `gold.forecast_daily` row carries its approved job id | `./scripts/bq.ps1 run sql/tests/test_forecast_provenance.sql -MaxBytes 50331648` -> 0 rows | `sql/tests/test_forecast_provenance.sql` | done - the test now compares `sha256(RTRIM(stored_body))` to the frozen constants and every row id to the approved id; first run `fleetiq_20261206_132001_1d5b25` wrote no bill (charged its 50,331,648 B cap per D37), corrected test green at F3's run `fleetiq_20261206_132045_7dc4d0` |
| F2 | Exp 1 scoring guard | `forecast_model_holdout.sql` emits a score only when the eval model's current `CREATE_MODEL` job id equals `fleetiq_20261206_105736_2cd3d4`; a wrong-id copy emits none | run the file, then a copy bound to a wrong job id | `sql/exports/forecast_model_holdout.sql` | done - published score `fleetiq_20261206_132151_2ea011` (999,016 processed / 41,943,040 billed / cap 50,331,648); wrong-id copy `fleetiq_20261206_132225_d7dc60` emitted no score (gate CTE fired) |
| F2 | Exp 2 scoring guard | `forecast_exp2_model_holdout.sql` emits a score only when its model's current `CREATE_MODEL` job id equals `fleetiq_20261206_114153_2e1251`; a wrong-id copy emits none | run the file, then a copy bound to a wrong job id | `sql/exports/forecast_exp2_model_holdout.sql` | done - published score `fleetiq_20261206_132256_94c337` (972,688 / 41,943,040 / cap 50,331,648); wrong-id copy `fleetiq_20261206_132326_f13720` emitted no score |
| F3 | Provenance verification (green) | `test_forecast_provenance.sql` returns 0 rows over the frozen bodies, the approved ids and the 98-row table shape | `./scripts/bq.ps1 run sql/tests/test_forecast_provenance.sql -MaxBytes 50331648` -> 0 rows | `sql/tests/test_forecast_provenance.sql` | done - `fleetiq_20261206_132045_7dc4d0` (3,891,118 / 31,457,280 / cap 50,331,648) returned 0 offending rows: both bodies hash to `18a6b314...` / `0aeab9cd...`, every row carries its approved job id |

Chart 04 now lands in Arc C with the other page sections (plan: "page edits land serially in one
pass at C"); A5 ships the data and the extract. That is a deviation from the plan's A5 wording and is
reported to Daniel, not applied silently.

Job roles, so this record is not read wrong. The **score jobs** are `fleetiq_20261206_132151_2ea011`
(exp 1) and `fleetiq_20261206_132256_94c337` (exp 2): these emit the published numbers in Tables 1-3
and are the `scoring_job_id` on every gated row. The **export job** is
`fleetiq_20261207_090032_68f18f` (18,466,446 processed / 52,428,800 billed / cap 67,108,864): it gates
and reshapes rows that are already model-gated, and its `metrics` block is **recorded, not produced
here** - every figure is copied unchanged from the score job that emitted it (`source: "recorded"`,
`job_id` = that score job), and the export recomputes the same figures only as a check. If any
recomputed value differs from the frozen constant, or is NULL on either side, `verify` counts it, and
if any row's date departs from the frozen calendar or lands in a training window the date gate counts
it; either way the query emits **no payload at all**. The final gate also requires the gated rows to
number 84 eval + 14 live + 28 exp2. The four negative proofs, each at cap 67,108,864:
`fleetiq_20261207_082223_cbd28f` (NULL on one side) **zero rows**,
`fleetiq_20261207_082255_b67ad7` (all 14 live rows gated away) **zero rows**,
`fleetiq_20261207_082334_afe79b` (one eval forecast +1,000 trips) **zero rows**, and
`fleetiq_20261207_082408_f796f3` (all three approved ids wrong) **zero rows**. The date negative
proofs are the two jobs named under `Holdout:` below; bq printed no header and no payload for any of
them. Captures are `docs/evidence/forecast-extract-null-one-side.txt`,
`forecast-extract-live-dropped.txt`, `forecast-extract-perturbed.txt`,
`forecast-extract-wrong-approved.txt`, `forecast-extract-date-shift-train.txt` and
`forecast-extract-date-shift-forward.txt` (the last two 431 B each). The earlier runs of the
perturbed and wrong-approved files (`..._074347_a60ba4`, `..._074421_7127b6`, `..._074644_5d7f0c`,
`..._074721_9eebd3`) stay in the log as superseded attempts, as does
`fleetiq_20261207_085813_77a7bf` - a first date-shift attempt that BigQuery rejected on syntax
("Correlated subqueries ... not supported") before the counts were rewritten as a `UNION ALL`; it
returned no rows and is superseded by `fleetiq_20261207_085906_2f6b6f`. The 493 B wrong-approved
capture they left was replaced by the zero-row capture from `fleetiq_20261207_082408_f796f3`.

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| A7 | Deferred oracle run at the milestone gate | `test_gold_oracle` runs once, at or before the M-04 milestone gate, its billed bytes quoted, so M-04 is not signed off on a gate that skipped it. **Not authorized for this arc** (Daniel, 2026-12-06) | `./scripts/gate.ps1` and the job's `bytes_billed` in `docs/costs/run-log.csv` | `docs/costs/forecast.md` | deferred - **18,344 MiB billed on 2026-11-26 at a 25 GiB cap, about $0.11**; nothing in A2-A6 runs it |

The arc's own wrapper calls stay under the proposed 4 GiB ceiling (3,852 MiB worst case, D39/D41/D43); the
oracle is a separate, named cost carried to the milestone gate. The five new test files and the five new eval files are run one at a time through
`scripts/bq.ps1` while A2-A6 are in flight, so no full gate is required to tick them. If the
milestone cannot PASS without the oracle, the arc stops and says so.

## Evidence record - M-04

## Evidence record — M-06

```
M-06 — FAIL (recorded bypass)     (2026-12-08)
Verdict: M-06 FAIL solely because Arc C had no separate plan gate; Daniel accepted the bypass 2026-12-08 (documented at tasks/todo.md:362,368).
Door: committed `e91edad` and pushed.
Changed: site/index.html, README.md, docs/screenshots/case-study-1440.png, docs/screenshots/case-study-390.png, docs/screenshots/case-study-hero.png, sql/exports/zone_centroids.sql, docs/costs/allocation.md, docs/costs/run-log.csv, docs/decisions.md, docs/evidence/sql-manifest.txt, docs/evidence/m06-gate-1.txt, docs/evidence/m06-gate-2.txt, tasks/todo.md | Index: HEAD `adc587e`, 13 changed or untracked paths before commit.
Gates: Gate 1 `docs/evidence/m06-gate-1.txt` (Helm-run) and the independent Gate 2 `docs/evidence/m06-gate-2.txt` (reviewer-run in a disposable copy, byte-identical capture) - both exit 0, `tests 22/22 evals 27/27 - PASS`, provenance 49 executions, stack unchanged, manifest `792977d18b64d0b972841735da3cb8e195e1f6718e4b005288e104bc5fca36d1` (8,808 B, 94 entries).
Holdout: the reviewer's independent cases and outcomes, all passed: the corrected chart label at 390 px, Saturday 03:00, yield, N=975 displayed `975 / 975 vehicles allocated`; the equal-remainder fixture gave the seats to string IDs `1` and `10` (STRING order, matching the SQL); forecast and allocation payloads matched their JSON files byte for byte; the 260 geographic weekly trip sums equal the frozen 272,085,511; the three checked-in screenshots matched fresh Playwright captures byte for byte; the page reloaded offline at 390 px with no horizontal overflow. Automated axe coverage was blocked by a ChromeDriver/Chrome version mismatch; manual keyboard checks passed.
The centroid extract job `fleetiq_20261208_132454_360638` (10,485,760 B billed of a 33,554,432 B cap); month-to-date `105.41 GiB` of the 250 GiB ceiling (the latest guard line quoted in the record); D40 reconstructed in `docs/decisions.md` from the plan's citation (no ruling invented); the reviewer's Medium finding (the decision-lab chart described the ten "busiest pickup zones" while ranking allocated vehicles) found and fixed; the bypass above; withholdings that stay: spend unverified against a billing export, `bench PASS` withheld by D37, M-02a UNPROVEN, Data Studio canvas unbuilt by D38, axe accessibility unverified.
Open: spend UNVERIFIED against a billing export; `bench PASS` withheld by D37; M-02a UNPROVEN; Data Studio canvas unbuilt by D38; axe accessibility UNVERIFIED.
```

M-04 - GATES GREEN, REVIEW PENDING     (2026-12-06; fifth finding set 2026-12-07)
Verdict: no milestone verdict yet. `scripts/gate.ps1` is green on the final tree - `tests 19/19 evals 26/26 - PASS`, exit 0 - but `helm/shipwright-reviewer` has not run, and the author does not sign off its own milestone.
Door: two-way - local files and BigQuery reads only; no table written by the gate, no publish, no deploy. Nothing committed or pushed.
Tree: HEAD `e5a1bbe9331f2cd8f4d6088a39a9f2ae8a65739f`, 61 changed or untracked paths at the fifth-review pass (the 40-path tree plus the `docs/evidence/` captures and the files this pass rewrote).
Acceptance: `docs/specs/SPEC-demand-forecast.md` rev 3a item 5 - `./scripts/gate.ps1` ends green, `tests 19/19 evals 26/26`, exit 0, new tests and cases discovered. Met.
Plan round: round 3, `plan-reviewer-sol` (GPT-6.2 Sol) REVISE with six findings on 2026-12-06; revisions 3a/3b recorded, build proceeds under D39/D43/D44 with no CLEAR.
Holdout: the reviewer's independent holdout attacks, each run against the export at cap 67,108,864 and each defeated by the gate it targets, returning **zero rows** with no `payload` header: approved-row value perturbation `fleetiq_20261207_082334_afe79b` (one eval forecast +1,000 trips - the recomputed metric differs and `verify` counts it); NULL side `fleetiq_20261207_082223_cbd28f` (frozen `mae_model` NULL - the NULL-rejecting predicate counts it); series row count `fleetiq_20261207_082255_b67ad7` (all 14 live rows gated away - the per-series 14 gate stops it); and date shift into the training window `fleetiq_20261207_085906_2f6b6f` (one eval row moved 2022-09-09 -> 2022-09-08). The date shift **did not** fail before this fix: the row count stayed 84, every metric stayed unchanged, and the export emitted a payload; after the fix it returns zero rows, and so does the forward shift `fleetiq_20261207_085947_29f2d9` (2022-09-09 -> 2022-09-10, proving the EXCEPT in both directions - one date missing and one extra).
Date gate: `expected_dates` holds exp1 eval 2022-09-09..2022-12-01, exp1 live 2022-12-02..2022-12-15 and exp2 2022-11-04..2022-12-01; the export's `(experiment, model_version, forecast_date)` set is compared to it by `EXCEPT DISTINCT` in both directions (`date_missing`, `date_extra`), with `date_duplicate` for a repeated key and an explicit training-window exclusion (no exp1 row on or before 2022-09-08, no exp2 row on or before 2022-11-03); any mismatch, duplicate or exclusion hit emits no payload row. Captures `docs/evidence/forecast-extract-date-shift-train.txt` and `forecast-extract-date-shift-forward.txt`.
Gates: gate 7 is the signing run - `./scripts/gate.ps1` (no flags, one script, on the final tree) -> `docs/evidence/m04-gate-7.txt`, 291 lines, 21,969 B, `GATE_EXIT=0`, manifest `5529c97f8b548f7c0af888baa34a3ebabfd7795c56ca2ce3b443069e7625296d` (8,808 B).
  Gates 6, 5, 4 and 3 are intermediate trees and gate 2 is historical: each was re-earned on an intermediate tree, so gate 7 is the one that matches the SQL and scripts on disk now.
  This fourth-review pass rewrote `verify` (NULL-rejecting) and added the per-series row-count gate after gate 5, so Daniel re-ran `./scripts/gate.ps1` on the frozen tree; gate 7, not gate 5, binds this pass.
  `stack digest at gate start - 6 script(s), 81 SQL file(s), manifest sha256 5529c97f8b548f7c0af888baa34a3ebabfd7795c56ca2ce3b443069e7625296d`
  `discovery OK — 19 tests set-equal both ways, 26 evals set-equal across case list, manifest and directory`
  `provenance OK — 45 executions, each proved by path, body hash, marker, clock and cap`
  `stack digest at gate end - 6 script(s), 81 SQL file(s), manifest sha256 5529c97f8b548f7c0af888baa34a3ebabfd7795c56ca2ce3b443069e7625296d`
  `stack OK — 6 script(s) and 81 SQL file(s) unchanged from start to end`
  `tests 19/19 evals 26/26 - PASS`
  last line `GATE_EXIT=0`. `docs/evidence/sql-manifest.txt` rewritten by that script, 8,808 B, `manifest_sha256=5529c97f8b548f7c0af888baa34a3ebabfd7795c56ca2ce3b443069e7625296d`.
  No `-Inject` was passed, so no injection ran in either gate run; the default checks are discovery set-equality, the in-run provenance replay and the stack digest.
Oracle: `test test_gold_oracle OK` at its 25 GiB cap. The paid run, `docs/evidence/m04-gate.txt`, is job `fleetiq_20261206_122236_ff15e0`: 19,234,389,100 B processed, **19,235,078,144 B billed (18,344.00 MiB)**, cap 26,843,545,600 B. The historical cached re-run, `docs/evidence/m04-gate-2.txt`, is job `fleetiq_20261206_125117_ee5c2d`: processed 0, **billed 0** - a cache hit on the same SQL hash and unchanged tables, so the green record costs nothing past the first run.
Run 1 is recorded, not hidden: it ended `exit=1` on one transport failure, not a tree defect - `eval counter_zero_distance` job `fleetiq_20261206_122926_f462b9`, `Could not connect with BigQuery server due to: ServerNotFoundError('Unable to find the server at bigquery.googleapis.com')`, billed unknown, so `provenance FAIL - 1 problem(s): sql/evals/counter_zero_distance.sql: no job JSON`. That eval re-ran alone green (`2308427` = expected, job `fleetiq_20261206_124024_7bcb2a`, billed 0; capture `m04-counter-zero-distance-rerun.txt`), and run 2 was authorised by Daniel.
Provenance of the sweep the record quotes: `sql/bench/forecast_partial_day_sweep.sql` re-ran through `scripts/bq.ps1` at its 48 MiB cap as job `fleetiq_20261206_121658_e8ac72`, sha `13cd08fb72646cf8261137735e4dff31793e7c6d461df0723d6b83c297818fb9` - the file's current hash, closing the `59f8c9c0` mismatch left by the NUL strip. It returned the same 29 flagged dates in the same order over 1,741 judged days; capture `m04-sweep-rerun.txt`.
Review:
  FAIL 1 - A2/A4 predicates did not actually bind provenance: the stored-body and current-job checks did not prove the execution that produced the rows.
  FAIL 2 - the export stamped old job ids on recomputed numbers: a figure computed by the export carried a score job's id instead of the score job's recorded constant.
  FAIL 3 - the export returned a payload on a NULL-filled fixture: a NULL on either side of a metric made `verify` evaluate UNKNOWN, so `bad` stayed 0 and an unverified score was published.
  Fourth finding set - closed the NULL comparison and added the per-series row-count gate; seven negative proofs, each zero rows: null-fill `fleetiq_20261207_082059_624488`, null-one-side `fleetiq_20261207_082223_cbd28f`, live-dropped `fleetiq_20261207_082255_b67ad7`, perturbed `fleetiq_20261207_082334_afe79b`, wrong-approved `fleetiq_20261207_082408_f796f3`.
  Fifth finding set - the export verified counts and values but not dates: moving one eval row from 2022-09-09 to 2022-09-08 (the last training date) still emitted a payload. Closed by the frozen-calendar `EXCEPT`-both-ways check, the duplicate check and the explicit training-window exclusion in `sql/exports/forecast_extract.sql`, proved by date-shift-train `fleetiq_20261207_085906_2f6b6f` and date-shift-forward `fleetiq_20261207_085947_29f2d9`, both zero rows. The first attempt `fleetiq_20261207_085813_77a7bf` was rejected on syntax (correlated subquery) and is superseded.
Forecast results, three tables in `docs/costs/forecast.md`, none superseding another:
  Table 1 - exp 1, frozen, 84-day holdout 2022-09-09..2022-12-01: MAE 23,479.726183 vs baseline 11,958.690476, relative MAE 1.963403, MASE 0.275682 vs 0.140410 (`D` 85,169.510007, 1,349 pairs), MAPE 3,809.584089% (the truncated final day owns the percentage).
  Table 2 - exp 2, frozen, 28-day holdout 2022-11-04..2022-12-01: MAE 15,457.273323 vs 16,420.107143, relative MAE 0.941363, MASE 0.544104 vs 0.577996 (`D` 28,408.694805, 308 pairs), MAPE 10,571.780396%.
  Table 3 - partial days excluded from both sides: exp 1 n 82, MAE 21,165.376291 vs 9,835.646341, relative 2.151905, `D` 82,591.395367 (1,295 pairs); exp 2 n 27, MAE 11,101.738047 vs 12,271.037037, relative **0.904711**, `D` 28,274.644951 (307 pairs). Exp 1 loses to the baseline and by more under the rule; exp 2 still beats it and by slightly more. The frozen case `forecast_baseline_mae_holdout` stays 11,958.690476.
Spend: arc A's own calls, measured, stay inside their envelope (D39):
  arc A (A2-A6)                     1,193,279,488 B   (1,138 MiB)
  envelope                          4,294,967,296 B   (4 GiB)
  remaining                         3,101,687,808 B
  The milestone gate is outside that envelope by `SPEC-demand-forecast.md` §Spend envelope, and this pass states it separately:
  gate run 1 (oracle paid)        20,210,253,824 B   (18.822 GiB, 90 ledger rows, plus 1 job with unreadable billing that never reached the server)
  gate run 2 (oracle cached)         975,175,680 B   ( 0.908 GiB, 90 rows)
  sweep provenance re-run             52,428,800 B
  eval re-check                       20,971,520 B
                                   --------------
  this pass                        21,258,829,824 B   (19.799 GiB, 186 rows)
  The oracle is 19,235,078,144 B of it, about $0.11. Month-to-date billed went 54.57 GiB -> 74.30 GiB across the 12-06 gate, and to **80.51 GiB of 250 GiB** after gate 7's last guard check, against the 250 GiB project ceiling.
What did not run:
  - nothing left in A5's data path: `sql/exports/forecast_extract.sql` and `site/data/forecast.json`
  shipped and re-run 2026-12-07 (job `fleetiq_20261207_090032_68f18f`); the page section stays C3.
  - Extract, final: job `fleetiq_20261207_090032_68f18f` (18,466,446 processed / 52,428,800 billed / cap 67,108,864), 126 rows = 84 eval + 14 live + 28 exp2 with all three date ranges verified, cell 44,006 B sha `03c84a51...9b8c`; the export emits recorded metrics with a verifying recomputation and a frozen-calendar/date gate with training-window exclusion, and the four attacks below each returned zero rows: `fleetiq_20261207_082223_cbd28f` (NULL one side), `fleetiq_20261207_082255_b67ad7` (live series gated away), `fleetiq_20261207_082334_afe79b` (perturbed value), `fleetiq_20261207_082408_f796f3` (wrong approved ids), plus `fleetiq_20261207_085906_2f6b6f` (date shift into the training window) and `fleetiq_20261207_085947_29f2d9` (date shift forward).
  - Chart 04, which moved to Arc C with the other page sections.
  - `-Recompute`, which is not part of the milestone gate command and would re-read silver.
  - Any `-Inject` negative proof in this pass; the injections already recorded in A4 stand on their own captures.
  - The milestone reviewer PASS. Commit, push, publish, deploy.
Deferrals, named: A5's data shipped 2026-12-07; only the dashboard chart 04 and the remaining page
sections land in Arc C. M-02a remains **UNPROVEN, no defect** (closed by Daniel 2026-12-04); `bench PASS` stays withheld by D37. The model is not retrained on the 2022-09-18 flag or on the 27 March-April 2020 collapse days; the record states that rather than smoothing it. Row-level security, scheduling and any live report stay unbuilt (D38).
Open: the reviewer's verdict; the A5/C3 page work; and the fact that the frozen MAPE headline is a diagnostic distorted by one truncated day, which the corrected Table 3 pair exists to show.
## Ledger - M-05 (allocation engine) - Arc B

Spec: `docs/specs/SPEC-allocation-engine.md`, revision 2 (contract of record). Plan:
`tasks/plan-m04-m05.md` Arc B. Written 2026-12-07. Pass A 2026-12-08 ran the extract twice and both
runs returned zero rows - see B2; every row stays unticked until its own output is quoted here, in
`NOW.md` or in `HISTORY.md`. A diagnostic pass on 2026-12-08 named the refusal (B2) and stopped: it
is a data fact against the spec's fixed 260 zones, not a SQL defect. Pass D proved that fact with
`sql/bench/allocation_zone_gap.sql`, recorded it as D47, corrected the verify checks (the 260-entry
dictionary now comes from `gold.zone_dim`; `zones_vs_daily` is a subset check) and admitted the
first payload (B2).
Caps are the spec's Spend envelope, one wrapper call each (the guard's own 100 MiB is charged on
every call and is not repeated): extract 100,663,296 B; apportionment test 33,554,432 B; marts
test 100,663,296 B; backtest test 134,217,728 B; eval 33,554,432 B; negative extract 100,663,296 B.

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| B2 | Allocation SQL: slots, zones, peak slot, reference at N=200, verify block | one row, one JSON column; 260 zones; 42,173-long parallel arrays zipping to the profile; each W>0 reference vector sums to 200, zero weight stays zero, rule recomputed independently; W=0 all-zero and marked empty; bad = 0 before any cell is emitted | `./scripts/bq.ps1 run sql/exports/allocation_extract.sql -MaxBytes 100663296` | `sql/exports/allocation_extract.sql` | done - first runs refused (zero rows): `fleetiq_20261208_092200_89bbfd` 3,930,404 processed / 20,971,520 billed / cap 100,663,296; re-run `fleetiq_20261208_092957_561403` cache hit, 0/0/100,663,296. Diagnostic `fleetiq_20261208_095415_6f3008` (2,788,106 / 20,971,520 / cap 100,663,296, capture `docs/evidence/allocation-verify-diag-3.txt`) named `zones_count` (`zones=259 expected=260`) and `zones_vs_daily` (set equality against the 119-day read), all 18 other checks 0. D47 proved the cause (zone 103, zero accepted trips) and the checks were corrected (dictionary from `gold.zone_dim`, daily subset of profile), then the extract ran green: `fleetiq_20261208_103914_2c0d8f` 2,796,400 processed / 31,457,280 billed / 98,404 ms / cap 100,663,296, **one row, one JSON cell**, payload 902,643 B sha256 `7036895bff58b5abe497b4fa6af67eb2bed2525175e1458222a6cfa5b94d4caf`, admitted to `site/data/allocation.json` and `docs/evidence/allocation-extract-cell.json`. B4 shape checked on the payload: 260 zones (260 distinct, zone 103 present with 0/0/0 allocation), slots 42,173 each with zone_index 0..259, reference sums 200/200/200 at n=200, backtest 8 weeks x 42 N stops x 3 strategies = 126 rows |
| B3 | Backtest in the same extract: weekly W/W-1, D42 recompute, 8 weeks x 42 N stops, aggregates | demand_W is W's row-only total; served LEFT JOINs Z_alloc; sum-to-N per (week, strategy, N); volume and baseline integer served totals exactly equal; weeks/n_values/rows = 8/42/126 | same file and cap | `sql/exports/allocation_extract.sql` | the backtest block is in the admitted payload (`2c0d8f`): 8 weeks, 42 N stops, 126 aggregate rows, and the extract's `bt_sum`/`bt_empty_mark`/`bt_bounds`/`bt_demand`/`bt_control` checks were all 0 (the `bad = 0` gate emitted the cell). The independent backtest test is T, and it has run since: `fleetiq_20261208_105608_f6b75d` returned zero rows (478,043 processed / 10,485,760 billed / cap 134,217,728), quoted in T's row below |
| T | Three SQL tests | apportionment: sum, negative, zero weight, tie order over 4 vectors x N 1..10,000, the 4 worked examples, mutation liveness; marts: per-zone sums, zone sets, row count, missing/partial days, week starts; backtest: known-answer fixture (W-only, W-1-only, moved W actuals, capture 0.5), real-week sums, served bounds, control | `./scripts/bq.ps1 run sql/tests/test_allocation_apportionment.sql -MaxBytes 33554432`; `./scripts/bq.ps1 run sql/tests/test_allocation_marts.sql -MaxBytes 100663296`; `./scripts/bq.ps1 run sql/tests/test_allocation_backtest.sql -MaxBytes 134217728` | `sql/tests/test_allocation_apportionment.sql`, `sql/tests/test_allocation_marts.sql`, `sql/tests/test_allocation_backtest.sql` | done - all three returned zero rows, one at a time: apportionment `fleetiq_20261208_105250_91cdeb` (0 processed / 0 billed / cap 33,554,432); marts `fleetiq_20261208_105330_3e4a00` (14,974,026 / 31,457,280 / cap 100,663,296) after the D47 one-way zone correction; backtest `fleetiq_20261208_105608_f6b75d` (478,043 / 10,485,760 / cap 134,217,728). Two superseded attempts failed first on SQL bugs in the tests themselves, each charged its cap and unreadable bill: apportionment `fleetiq_20261208_105129_9bfa20` (`Column name w is ambiguous`), backtest `fleetiq_20261208_105404_ede648` (`Column name d is ambiguous`) - case-insensitive name collisions, aliased/renamed in the test; no data, threshold or frozen value changed. Captures in `docs/evidence/allocation-test-*.txt` |
| E | Eval case and the one-cell capture | `gold_zone_hour_profile_rows` = 42173, cases 27, manifest 22 tests / 27 evals; capture writes `site/data/allocation.json` only after the CSV/JSON/size procedure, with the job id and both hashes | `./scripts/bq.ps1 run sql/evals/gold_zone_hour_profile_rows.sql -MaxBytes 33554432` | `sql/evals/gold_zone_hour_profile_rows.sql`, `evals/cases.psd1`, `evals/manifest.psd1`, `site/data/allocation.json` | capture done - `site/data/allocation.json` 902,643 B sha256 `7036895bff58b5abe497b4fa6af67eb2bed2525175e1458222a6cfa5b94d4caf`, byte-for-byte the one admitted cell from `fleetiq_20261208_103914_2c0d8f` (CSV parsed, one row one field, JSON valid, under 2,097,152 B); `sql_sha256` `f6570787ba5c6014b27b51e4634423fc5aea31f8403444f60c91990606b9ac24`. The eval ran: `fleetiq_20261208_105639_4bd3c3` (0 processed / 0 billed / cap 33,554,432) returned the scalar `42173`, equal to the frozen case. Capture `docs/evidence/allocation-eval-profile-rows.txt` |
| N | Negative extract proof | a copy of the extract with one reference allocation moved by one vehicle (kept non-negative) returns zero rows / no payload at cap 100,663,296 B; the copy is transient and excluded from the manifest digest (D25) | `./scripts/bq.ps1 run sql/_rendered/allocation/wrongapproved_extract.sql -MaxBytes 100663296` | `sql/_rendered/allocation/wrongapproved_extract.sql` (transient, deleted after the run) | done - `fleetiq_20261208_110806_1ed077` 2,796,400 processed / 31,457,280 billed / 82,422 ms / cap 100,663,296, **zero rows, no payload**; capture `docs/evidence/allocation-extract-negative.txt` 432 B; guard `fleetiq_mtd_ddafe3e1` 386,764 / 20,971,520 / cap 104,857,600. The one change moves balanced zone 132 (13 -> 12) to zone 125 (1 -> 2); `sql_sha256` `fe7c3992a1cbc82fdb4fc74d0bf9c5b83d369e49b8c4199290c953507411f029` |

## Ledger - M-06 (portfolio completion) - Arc C

Plan: `tasks/plan-m04-m05.md` Arc C (C1-C5); no new spec - the sections carry the M-02c dashboard
specs and the M-04/M-05 data already shipped. Page edits landed serially in one pass, as the plan
requires. Written 2026-12-08. Every row ticks on its own output; the milestone verdict belongs to
`helm/shipwright-reviewer`.

| # | Task | Acceptance | Verify | Files | Status |
|---|---|---|---|---|---|
| C1 | Decision D40 - dashboards 02-05 ship as page sections; the Data Studio canvas stays NOT BUILT | dashboards 02-05 are sections of the one self-contained `site/index.html`; no canvas built; no CDN, no library, no fetch; opens offline from `file://` | playwright at 1440x900 and 390x844; `./scripts/gate.ps1` for the SQL stack | `site/index.html` | done - the geo, forecast and decision-lab sections are built in `site/index.html`, 1,127,230 B; self-contained: no CDN, no library, no fetch, offline from `file://` |
| C2 | Section 02 - geographic demand from zone centroids, no tiles | SVG centroid scatter from `gold.zone_dim`; 260 marks; weekly trips sum to 272,085,511 | playwright at 1440x900 and 390x844; `./scripts/bq.ps1 run sql/exports/zone_centroids.sql -MaxBytes 33554432`; `./scripts/gate.ps1` | `site/index.html`, `sql/exports/zone_centroids.sql`, `docs/costs/allocation.md` | done - centroid extract `fleetiq_20261208_132454_360638`: 12,454 processed / 10,485,760 billed / cap 33,554,432 B; 260 marks; weekly trips sum 272,085,511 |
| C3 | Section 03 - forecast | renders from `site/data/forecast.json`; every metric shown comes from the payload; exp 1 the model loses (relative MAE 1.963), exp 2 the model wins (0.941); MAPE a diagnostic only; live days dashed and labelled modelled-only | playwright at 1440x900 and 390x844; `./scripts/gate.ps1` | `site/index.html` | done - exp 1 relative 1.963403, exp 2 0.941363, read from the payload; MAPE labelled diagnostic; live days dashed as modelled-only |
| C4 | Section 04 - decision lab | all 168 slots; BigInt largest-remainder matching the SQL tie-break; sum = N verified across 72 combinations; the aria-label names the ten zones receiving the most vehicles | playwright at 1440x900 and 390x844; `./scripts/gate.ps1` | `site/index.html` | done - 168 slots; BigInt largest-remainder matches the SQL tie-break; sum = N over 72 combinations; reviewer finding fixed: the aria-label says the ten zones receiving the most vehicles |
| C5 | Screenshots regenerated and README status rewritten to match | three screenshots regenerated from the final page; README status matches the shipped state, every row sourced | playwright at 1440x900 and 390x844; `git diff --check` | `docs/screenshots/case-study-1440.png`, `docs/screenshots/case-study-390.png`, `docs/screenshots/case-study-hero.png`, `README.md` | done - `case-study-1440.png` 883,399 B, `case-study-390.png` 635,102 B, `case-study-hero.png` 71,420 B; README 4,008 -> 6,885 B with sourced rows |

M-06 - GATES GREEN, REVIEW PENDING     (2026-12-08)
Acceptance: `tasks/plan-m04-m05.md` Arc C - "C1 decision D40: dashboards 02-05 ship as page sections, canvas stays NOT BUILT · C2 section 02 geographic demand from zone centroids, no tiles · C3 section 03 forecast · C4 section 04 decision lab · C5 screenshots regenerated and README status rewritten to match."
Intent: dashboards 02-05 ship as page sections in the one self-contained `site/index.html` (D40); the Data Studio canvas stays NOT BUILT (D38).
Plan round: bypass accepted by Daniel 2026-12-08 - Arc C ran under his 2026-12-06 authorization of tasks/plan-m04-m05.md and the earlier spec gates (SPEC-demand-forecast, SPEC-allocation-engine); no separate Arc C plan gate ran, and the reviewer's final M-06 verdict was FAIL on this procedural ground only, with every product check passed (independent gate exit 0, tests 22/22 evals 27/27, the accessibility label finding closed). Arc C is page work (C1-C5) under that plan, written by Helm; the arc's specs had been gated earlier in the project (M-04 revision 3a under D39 with no CLEAR; M-05 revision 2 after a REVISE with 7 findings) and both milestones are PASS.
Changed: `site/index.html` 1,127,230 B; `README.md` 6,885 B (from 4,008 B); `docs/screenshots/case-study-1440.png` 883,399 B, `case-study-390.png` 635,102 B, `case-study-hero.png` 71,420 B; `sql/exports/zone_centroids.sql` 576 B; `docs/costs/allocation.md` 15,589 B; `tasks/todo.md` (this record); `docs/decisions.md` 38,799 B - its D40 reconstruction row quotes `tasks/plan-m04-m05.md` because no D40 entry was ever recorded.
Gates: Gate 1 `m06-gate-1.txt` (Helm-run) and Gate 2 `m06-gate-2.txt` (reviewer-run in a disposable copy), both 23,847 B, `GATE_EXIT=0`, `tests 22/22 evals 27/27 - PASS`, `provenance OK - 49 executions, each proved by path, body hash, marker, clock and cap`, `stack OK - 6 script(s) and 88 SQL file(s) unchanged from start to end`; manifest `792977d18b64d0b972841735da3cb8e195e1f6718e4b005288e104bc5fca36d1` (`docs/evidence/sql-manifest.txt`), reproduced from the 94 manifest entries.
Behavior: six data sections in the one page - volume, geography, forecast, allocation lab, seasonality, weekday - rendered from the inlined extracts (exec, forecast, allocation, zone centroids): no CDN, no library, no fetch, offline from `file://`; charts and the lab are keyboard-operable (focusable chart hosts with arrow keys, Home/End and live-region announcements; native range and radio controls); `SUM(alloc) = N` exactly over 72 combinations, e.g. `975 / 975 vehicles allocated` at N=975, Saturday 03:00, yield; the geo marks sum to 272,085,511 trips; the forecast and allocation payloads match their captured cells byte for byte.
Negative: the decision chart's aria-label mismatch was found and fixed - it now names the ten zones receiving the most vehicles (C4). The equal-remainder fixture handed the seats to string IDs `1` and `10`, proving the tie-break reads the id as a string. Arc B's SQL suite still carries the wrong-N and short-series cases: apportionment asserts `SUM(alloc) = N` for every N in 1..10,000 over four vectors including 3-positive and 2-equal; backtest asserts the sum equals N and served stays in bounds; marts flags a missing or partial day.
Holdout: the reviewer's independent cases and outcomes: the corrected chart label verified at 390 px, Saturday 03:00, yield, N=975 (`975 / 975 vehicles allocated`); the equal-remainder fixture giving the seats to string IDs `1` and `10`; byte-for-byte payload matches for forecast and allocation; the 260 geo trip sums equal to 272,085,511; the three screenshots matched by fresh captures; offline reload at 390 px with no horizontal overflow; axe blocked by a ChromeDriver/Chrome version mismatch, manual keyboard checks passed.
Review: `helm/shipwright-reviewer` (GPT-6.2 Sol) - the Medium accessibility finding is closed; the independent full gate is on file (`m06-gate-2.txt`); the final reviewer verdict was FAIL solely for the missing Arc C plan gate, bypass accepted by Daniel as above; M-06 is closed under that bypass, not under a reviewer PASS.
Spend: centroid extract `fleetiq_20261208_132454_360638` 12,454 B processed / 10,485,760 B billed / cap 33,554,432 B (guard `fleetiq_mtd_354f8e2d` 474,360 / 20,971,520 / cap 104,857,600). Gate 1 `m06-gate-1.txt`: 49 guard checks, first `guard: month-to-date billed 103.46 GiB (includes 20.00 MiB for this check)`, last `guard: month-to-date billed 104.43 GiB (includes 20.00 MiB for this check)`; one 30.00 MiB test job `fleetiq_20261208_145207_ea1483`; 1,010 MiB total. Gate 2 `m06-gate-2.txt`: 49 guard checks, first `guard: month-to-date billed 104.45 GiB (includes 20.00 MiB for this check)`, last `guard: month-to-date billed 105.41 GiB (includes 20.00 MiB for this check)`; one 30.00 MiB test job `fleetiq_20261208_154114_2fd5bd`; 1,010 MiB total. This repo's `docs/costs/run-log.csv` holds Gate 1's rows; the disposable copy's holds Gate 2's. Month-to-date 105.41 GiB of 250 GiB.
Open: nothing open for the product; the commit and push are Daniel's call; axe automated accessibility remains unverified (ChromeDriver/Chrome mismatch), manual keyboard checks passed.
