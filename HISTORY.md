# HISTORY — FleetIQ

## 2026-11-21 — promoted from research

Research topic converted (`brief.md`, `SPEC-map.md`, three specs, `screens/`), source material moved to
`docs/product/source/`, build repo initialised. Plan went to revision 7 through two review tiers; the Sol tier
rate-limited and is recorded `blocked` in `NOW.md`.

## M-01 — evidence

### Review round 1, 2026-11-24 — `helm/shipwright-reviewer` (GPT-6.2 Sol): FAIL

Five findings, all fixed:

1. HIGH — the gate could pass with no tests (`tests 0/0 evals 16/16 - PASS`). Fixed with
   `evals/manifest.psd1`: missing, empty, unlisted or silent files fail; a zero executed count and a
   loaded ≠ declared count fail; `-Inject no-tests` proves it.
2. HIGH — the 250 GiB guard undercounted because it summed the CSV (15 jobs, 3.83 GiB missing).
   Fixed: spend is queried from `INFORMATION_SCHEMA.JOBS_BY_PROJECT`, and every job logs a row on
   both paths from `bq show -j` bytes inside `try/finally`.
3. MEDIUM — the zero-counter proof read fixture expectations and re-implemented the CASE. Fixed:
   `sql/silver/silver_classify_body.sql` is the only copy of the rules, rendered into both
   `silver.yellow_trips_classified` and `bench.fixture_classified`.
4. MEDIUM — `-Phase bronze,silver` failed parameter binding. Fixed: the parameter takes a string
   array. The probe that still held a raw zone join was retired.
5. LOW — evidence drift. `NOW.md`, `HISTORY.md` and `docs/runbook.md` reconciled; `Holdout:` added.

### Review round 2, 2026-11-24 — `helm/shipwright-reviewer` (GPT-6.2 Sol): FAIL

Theme: **provenance — the gate proved a cap existed, not that the job ran that file.** Five
findings; each row below names the control that now catches it and the output that shows it working.

| # | Finding | Fix | Proof quoted below |
|---|---|---|---|
| 1 HIGH | Substituting a historical job id into every ledger row gave `cap verified ... OK (24 jobs)`, exit 0 | D19: `bq.ps1` prepends `-- fleetiq-provenance sha256:<hash>` to every submission; the gate requires marker, **body hash**, clock and cap from one `bq show -j`, for a row written this run | `provenance OK - 26 executions, each proved by body hash, marker, clock and cap`; the three-attack injection |
| 2 HIGH | Discovery failed open, and the eval directory was never enumerated | D21: both-way set equality for tests and evals; empty enumeration fails; a case list that loads short fails; `-Inject swap-eval` keeps the count and changes a file | `discovery OK - 8 tests set-equal both ways, 16 evals set-equal across case list, manifest and directory`; `inject swap-eval -> gate exit 1` |
| 3 HIGH | The guard summed SCRIPT parents **and** children (`208,250,339,328` vs `bq ls -j`'s `146,029,936,640`) and cast empty metadata to zero | D20: `IFNULL(statement_type,'') <> 'SCRIPT'`; D22: structured JSON into a typed integer, unknown fee refuses | `rollup_delta` `0` in one snapshot; `payload calls 0` on every refusal |
| 4 MEDIUM | Removing both accepted rows from `bench.fixture_classified` still produced zero violations — a missing left-join match counted as accepted | D23: two-way `EXCEPT DISTINCT` plus duplicate checks on both sides | `inject fixture-loss -> 1 offending row(s): caught` |
| 5 LOW | 150 GiB in `tasks/plan.md` and `README.md` (and `AGENTS.md`); an acceptance check still tested a forged CSV; a document claimed all five round-1 findings were fixed | ceiling corrected at every live site; the forged-CSV check is marked retired, not deleted; this table replaces the blanket claim | `rg -n '150 ?GiB'` now hits only the history: `docs/decisions.md` D6 (superseded) and the comment in `scripts/bq.ps1` explaining why the ceiling moved |

Two defects were found **by** these proofs, not by reading the code, and are recorded because they
narrow what the earlier statements meant:

- `TO_JSON_STRING(STRUCT(...))` embeds the field name, so the first conservation draft compared
  `expected_rule` against `reject_rule` and matched nothing. The fixture-loss injection caught it
  (`23 offending row(s)` on a tree that should have been clean). Both sides now alias to `label`.
- The first body-tamper attack changed a string that the probe file did not contain, so it was a
  no-op and the attack silently passed. It now appends a line.

### Review round 3 and audit, 2026-11-24 - FAIL, then KEEP AND PATCH

The third `helm/shipwright-reviewer` pass named two HIGH defects and two LOW overclaims. A
separate full audit returned KEEP AND PATCH with five evidence defects. All are closed; each row
names the control and the output that shows it.

| # | Finding | Fix | Proof |
|---|---|---|---|
| 1 HIGH | A hash proves content, not a distinct execution: two files with identical bodies at different paths both validated against one job id | D24: marker becomes `-- fleetiq-file:<relative-path> sha256:<hash>`; the gate requires path, marker hash, body hash, clock, positive cap and **one ledger row per path** | `inject dup-body B on A's job -> refused: job ... ran 'sql/_rendered/inject/same_a.sql', not 'sql/_rendered/inject/same_b.sql'`, exit 1 |
| 2 HIGH | The guard accepted a fee response naming another project and a `RUNNING` job, then ran the payload and exited 0; NULL billed bytes read as zero | D22: same project, the job id just submitted, state `DONE`; anything else refuses before submission, and a completed job with NULL or absent `total_bytes_billed` refuses | `other-project-fee`, `running-job-fee`, `other-job-fee`, `null-billed-fee`: `exit 2, payload calls 0, ledger rows 1` |
| 3 LOW | "Every submitted SQL carries a marker" was false for the wrapper's own metadata query | the metadata query is inline SQL and now carries the marker with the literal path `inline`; the exception is stated, not implied | `-- fleetiq-file:inline sha256:...` on the guard query; every ledger row names a path |
| 4 LOW | A claim that reordering cases is refused; discovery is set equality, so order cannot matter | words corrected: order is irrelevant by design; a same-count replacement, an extra file, a missing file and a truncated list each fail | `gate.ps1` header; `-Inject swap-eval` exit 1 |
| 5 AUDIT | `docs/runbook.md` quoted a `250 GiB ceiling` refusal dated 2026-11-21, when the ceiling was 150 GiB, and a fee message `bq.ps1` cannot print | both quotes removed; each replaced with `reconstructed from memory, not verbatim` or omitted with the reason stated | `docs/runbook.md` S4 and S4b |
| 6 AUDIT | 12 of 16 evals were regression against our own build; no independent anchor | new eval `anchor_public_2018_window` measures the public 2018 shard itself; the expected `1282` is what that shard returned under a 1 GiB cap | first run: `totalBytesProcessed` `822,971,008`, `totalBytesBilled` `823,132,160`, returned `1282`; `eval anchor_public_2018_window OK` |
| 7 AUDIT | The shim's `mode='fail'` branch existed but no case exercised it | case `metadata-query-failed` | `attack metadata-query-failed -> exit 2, payload calls 0, ledger rows 1 OK` |
| 8 AUDIT | `test_bronze_per_year` used a left join, so an **extra** `source_year` could not fail it | two-way set equality: a mismatched expected row and an unexpected actual year both surface | `test test_bronze_per_year OK` on the final run |
| 9 AUDIT | Every one of 539 ledger rows had an empty `bytes_processed` | `Get-JobStats` and `Get-GuardFee` read `totalBytesProcessed`; new rows carry it, older rows stay empty - no zero is invented | `processed=822971008` on the uncached anchor job; `processed=243` on the drop-negatives job |
| 10 AUDIT | `tasks/plan.md` said body hash only and that the build "freezes counters" | path + hash; the build prints the rule-table pass and the expected values were frozen from it | `tasks/plan.md` S9 and the acceptance contract |
| 11 REVIEW 4 | A marker-shaped string could be mistaken for proof if the check scanned the text instead of the first line | `-Inject marker-data`: a decoy naming file A sits in file B's body; only the first line counts | `inject marker-data honest B -> 0 failure(s); decoy text in stored SQL: True`; `inject marker-data A on B's job -> refused: job ... ran 'sql/_rendered/inject/data_b.sql', not 'sql/_rendered/inject/data_a.sql'` |
| 12 REVIEW 4 | `Test-Provenance` accepted any positive cap, so a job run with a different cap passed | the requested cap is recorded per execution and must equal `maximumBytesBilled` exactly; a missing cap fails | `inject missing-cap -> refused: job fleetiq_synthetic_nocap carries no cap`, `payload calls 0` |
| 13 REVIEW 4 | The gated tree had no digest, so the tree that produced the evidence could not be proved | four gating scripts hashed at gate start and end, plus a manifest hash over 35 SQL files; any change fails | `stack digest at gate start - 4 script(s), 35 SQL file(s), manifest sha256 27bc19ed0e1b5111`; `stack OK - 4 script(s) and 35 SQL file(s) unchanged from start to end` |

### Final gate, 2026-11-24 - superseded capture (25 executions)

**Superseded.** This 25-execution, 35-file run is kept as `docs/evidence/m01-final-gate-pregate.txt`
only. It predates the six-hour microsecond fix, the 300 GiB cycle and the 36-file SQL tree. The
capture that counts is the 27-execution run below.

The old capture is `docs/evidence/m01-final-gate-pregate.txt`, 167 lines, exit code on the last
line. Its last four lines:

```
  scripts/guard-attack.ps1 785066c470972f18547ad3dcd435ec36039239c39e01b0a404986da5ce808200
stack OK - 4 script(s) and 35 SQL file(s) unchanged from start to end
tests 8/8 evals 17/17 - PASS
GATE_EXIT=0
```

Those are the last four lines of the capture. Immediately above them sit the end-snapshot header
(`stack digest at gate end - 4 script(s), 35 SQL file(s), manifest sha256 27bc19ed0e1b5111`) and the
other three script hashes. The run printed `provenance OK - 25 executions, each proved by path, body
hash, marker, clock and cap`; the start manifest hash and the end manifest hash are both
`27bc19ed0e1b5111`. The SQL manifest in full is `docs/evidence/sql-manifest.txt`.

### Final gate with recompute, 2026-11-24 - the capture that counts

`docs/evidence/m01-final-gate.txt`, 198 lines, exit code on the last line. Run under Daniel's
one-time 300 GiB ceiling (`FLEETIQ_MTD_CEILING_GIB=300`, D26); the gate's first guard print reads
`254.28 GiB` and its last reads `273.11 GiB`, before the final check, which closed the cycle at
`273.19 GiB`. Last four lines:

```
  scripts/guard-attack.ps1 785066c470972f18547ad3dcd435ec36039239c39e01b0a404986da5ce808200
stack OK - 4 script(s) and 36 SQL file(s) unchanged from start to end
tests 8/8 evals 17/17 - PASS
GATE_EXIT=0
```

Manifest hash at start and at end: `821a323823440a55`, over 4 scripts and 36 SQL files.
`provenance OK - 27 executions`; the two extra are `recompute_foundation.sql` and
`silver_reject_counts_print.sql`.

### Six-hour boundary, 2026-11-24

`TIMESTAMP_DIFF(..., SECOND)` truncated the fraction, so a trip of six hours plus half a second
passed a rule that means "over six hours". The rule now compares microseconds against `21600000000`
(D27). Holdout, run through `scripts/bq.ps1` against `bench.fixture_classified`:

```
dropoff_datetime,duration_us,verdict
2021-06-01 12:00:00,21600000000,accepted
2021-06-01 12:00:00,21600000001,reject_out_of_range_timestamp
2021-06-01 12:00:01,21601000000,reject_out_of_range_timestamp
```

The fixture grew from 12 to 15 rows (three boundary rows) and `test_fixture_shape` expects 15.
The full rebuild measured the same seven counters, the same silver total and the same identity, so
no frozen value moved: the real data has no trip in the six hours plus fraction window.

### Final gate with recompute, 2026-11-24 - earlier capture

Full stdout is `docs/evidence/m01-gate.txt` (190 lines, header, stdout, exit code). Tail, verbatim:

```
discovery OK - 8 tests set-equal both ways, 17 evals set-equal across case list, manifest and directory
...
eval identity OK
eval anchor_public_2018_window OK
recompute: one live pass over silver.yellow_trips_classified
...
recompute silver_rows 272085511 OK
recompute counter reject_missing_dropoff 0 OK
recompute counter reject_negative_fare 679368 OK
recompute counter reject_unknown_zone_bucket 3527294 OK
recompute counter reject_null_fare 0 OK
recompute counter reject_zero_distance 2308427 OK
recompute counter reject_out_of_range_timestamp 677385 OK
recompute counter reject_null_zone 1741 OK
recompute identity bronze = silver + rejects 279279726 OK
provenance OK - 27 executions, each proved by path, body hash, marker, clock and cap

tests 8/8 evals 17/17 - PASS
GATE_EXIT=0
```

The recompute job is `fleetiq_20261124_200825_790462`, `billed 18,330.00 MiB`, `cap 30 GiB`.
Month-to-date at its last check: `232.21 GiB`.

Injections, each captured in `docs/evidence/`:

```
inject drop-negatives -> identity delta 679368
identity FAILED as expected - the check can go red
INJECT_EXIT=1
```

```
inject no-tests -> gate exit 1
gate refused to pass with no tests - good
INJECT_EXIT=1
```

```
attack other-project-fee -> exit 2, payload calls 0, ledger rows 1 OK
attack running-job-fee -> exit 2, payload calls 0, ledger rows 1 OK
attack other-job-fee -> exit 2, payload calls 0, ledger rows 1 OK
attack null-billed-fee -> exit 2, payload calls 0, ledger rows 1 OK
attack metadata-query-failed -> exit 2, payload calls 0, ledger rows 1 OK
attack clean -> exit 0, payload calls 1, ledger rows 2 OK
guard attack OK - refusals happen before submission, and the fee changes the decision
ATTACK_EXIT=0
```

After that gate, two comment lines in the `scripts/bq.ps1` docblock changed and then changed again.
Both were restored to the exact pre-gate wording at the time, so that tree matched the tree that
produced `docs/evidence/m01-gate.txt`. That claim is historical: the later six-hour fix changed the
SQL and the wrapper again, and the current tree is the one behind `m01-final-gate.txt`.

### Build, 2026-11-24 (`./scripts/build.ps1 -Phase bronze,silver`, exit 0)

Counters, quoted from the build run:

```
reject_rule,rows_rejected
reject_missing_dropoff,0
reject_negative_fare,679368
reject_null_fare,0
reject_null_zone,1741
reject_out_of_range_timestamp,677385
reject_unknown_zone_bucket,3527294
reject_zero_distance,2308427
```

```
bronze_rows,silver_rows,reject_rows,identity_holds
279279726,272085511,7194215,true
```

`silver_build.sql` billed **18,694 MiB**, cap 60 GiB. The classification view and the fixture view
were both rendered from `sql/silver/silver_classify_body.sql`.

### Gate, 2026-11-24 (`./scripts/gate.ps1 -Phase foundation -Recompute`, exit 0) — superseded

This block is the 16-eval run, kept as history. The capture that counts is the 27-execution,
198-line run in `docs/evidence/m01-final-gate.txt`; `m01-final-gate-pregate.txt` and
`m01-gate.txt` are older captures, kept only so the record shows what changed.

Verbatim stdout; the per-job `guard:` and `job ...` lines are omitted here only because they repeat
once per execution - the full log is in the session, and one job line is quoted after the block.

```
discovery OK - 8 tests set-equal both ways, 16 evals set-equal across case list, manifest and directory
test test_bronze_per_year OK
test test_bronze_total OK
test test_counters_agree OK
test test_fixture_rules OK
test test_fixture_shape OK
test test_identity OK
test test_no_zero_counter OK
test test_rule_names OK
eval bronze_total OK
eval bronze_year_2018 OK
eval bronze_year_2019 OK
eval bronze_year_2020 OK
eval bronze_year_2021 OK
eval bronze_year_2022 OK
eval silver_total OK
eval counter_out_of_range_timestamp OK
eval counter_missing_dropoff OK
eval counter_unknown_zone_bucket OK
eval counter_null_zone OK
eval counter_negative_fare OK
eval counter_null_fare OK
eval counter_zero_distance OK
eval rejects_sum OK
eval identity OK
recompute: one live pass over silver.yellow_trips_classified
recompute silver_rows 272085511 OK
recompute counter reject_out_of_range_timestamp 677385 OK
recompute counter reject_negative_fare 679368 OK
recompute counter reject_null_zone 1741 OK
recompute counter reject_missing_dropoff 0 OK
recompute counter reject_null_fare 0 OK
recompute counter reject_unknown_zone_bucket 3527294 OK
recompute counter reject_zero_distance 2308427 OK
recompute identity bronze = silver + rejects 279279726 OK
provenance OK - 26 executions, each proved by body hash, marker, clock and cap

tests 8/8 evals 16/16 - PASS
```

The recompute pass itself:

```
job fleetiq_20261124_183838_1a7faa ok  billed 18,330.00 MiB  elapsed 6664 ms  cap 30 GiB  sha256 3f32f173116d
```

`provenance OK - 26 executions` is 8 tests + 16 evals + the recompute file + the counter print. The
`sha256` on the job line is the same hash the job carries in its marker.

### Negative proofs, 2026-11-24

`./scripts/gate.ps1 -Inject drop-negatives` → exit 1:

```
inject drop-negatives -> identity delta 679368
identity FAILED as expected - the check can go red
```

`./scripts/gate.ps1 -Inject no-tests` → exit 1:

```
gate FAIL - discovery does not match what is declared (2 problem(s)):
  discovery returned no test files under <tmp>\fleetiq_no_tests_ffab3a
  8 declared test(s) not on disk: test_bronze_per_year.sql, test_bronze_total.sql, test_counters_agree.sql, test_fixture_rules.sql, test_fixture_shape.sql, test_identity.sql, test_no_zero_counter.sql, test_rule_names.sql
inject no-tests -> gate exit 1
gate refused to pass with no tests - good
```

`./scripts/gate.ps1 -Inject swap-eval` → exit 1 (same 16 cases, one file swapped):

```
gate FAIL - discovery does not match what is declared (3 problem(s)):
  the case list repeats file(s): bronze_year_2018.sql
  manifest eval(s) with no case: bronze_total.sql
  eval file(s) on disk with no case: bronze_total.sql
inject swap-eval -> gate exit 1
same count, different set: refused - good
```

`./scripts/gate.ps1 -Inject forge-ledger` → exit 1. A ledger row is seeded with a historical job id,
in memory, so the evidence CSV is never rewritten:

```
inject forge-ledger positive control (this run's own job) -> accepted as designed
inject forge-ledger A historical job id, hash and marker both valid -> refused as designed
inject forge-ledger B returned body altered, marker intact -> refused as designed
inject forge-ledger C ledger hash replaced -> refused as designed
provenance attack caught all three, and the honest row passed
```

Attack A is the round-2 attack: the row carries the same file, the same hash and a **job that really
ran that file on a previous run**. Marker and body both match, so only `creationTime < gate clock`
can reject it — and it does. B keeps the marker and tampers with the body. C keeps the job and
tampers with the ledger hash.

`./scripts/gate.ps1 -Inject fixture-loss` → exit 1:

```
inject fixture-loss -> 1 offending row(s): caught
inject fixture-duplicate -> 1 offending row(s): caught
fixture conservation fails on a lost row and on a repeated row
```

### Holdout

`Holdout:` reviewer's zone-dimension check re-run — 263 rows / 260 distinct `zone_id`, 103 appears
×3, 56 ×2, and zero duplicate keys after the `DISTINCT` projection (`263 - 260 = 3` duplicated
rows, all collapsed).

### Git

At signoff, one commit existed, `24227f1` "index: add the map line" (2026-11-23 22:20 +0200), adding `NOW.md` only. A second commit, `e5a5ae2` "docs: bind specs to local source material" (2026-11-26 04:13 +0200), was added later. Neither is from this work, and both are left as they are - not amended, squashed or reset. No commit, push or publish was made by this work.

### Still unproven

S3's project-scoped budget: refused with `INVALID_ARGUMENT` while the project was unlinked, so `sql/00_setup/budget.json` did not exist at signoff. After D29 the project is linked and the create may be retryable; it has not been retried. The plan-review gate has no CLEAR at either tier and is `blocked` on a provider usage limit; it stays `blocked`, and the milestone PASS does not waive it.

## M-01 signoff, 2026-11-24 - PASS (GPT-6.2 Sol)

**Verdict: M-01 PASS — GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-11-24.**

Door, in substance: **two-way for the sandbox checkpoint.** The work is reversible and touches no
billing link, no credential and no published surface. Billing is not authorized, publish is not
authorized, and M-02 is not authorized.

That was the state at signoff; the billing link was added on 2026-11-26 (D29), after the gate.

The signoff rests on `docs/evidence/m01-final-gate.txt` (198 lines, `GATE_EXIT=0`):

```
stack digest at gate start - 4 script(s), 36 SQL file(s), manifest sha256 821a323823440a55
discovery OK - 8 tests set-equal both ways, 17 evals set-equal across case list, manifest and directory
... 8 tests OK, 17 evals OK ...
recompute identity bronze = silver + rejects 279279726 OK
provenance OK - 27 executions, each proved by path, body hash, marker, clock and cap
stack OK - 4 script(s) and 36 SQL file(s) unchanged from start to end
tests 8/8 evals 17/17 - PASS
GATE_EXIT=0
```

Final recompute job `fleetiq_20261124_213830_f6d360`, billed `18,330.00 MiB`, cap 30 GiB, processed
`19,219,590,154` bytes. Final spend `273.19 GiB`, under Daniel's one-time 300 GiB (D26); the 250 GiB
default is back, so no job runs until the month rolls over.

Two non-blocking LOW findings on the record were closed after the verdict, docs only:

1. The plan's evidence allowlist did not name every capture on disk. `tasks/plan.md`, "File
   boundaries", now lists the current seven and the three superseded captures
   (`m01-gate.txt`, `m01-final-gate-pregate.txt`, `m01-gate-norecompute.txt`) by exact path.
2. `docs/evidence/m01-gate.txt` still called itself the final gate. Its first line now reads
   `# FleetIQ M-01 gate - SUPERSEDED, kept as history`, and the third header line names
   `m01-final-gate.txt` as the capture that counts.

`tasks/todo.md` also carried a stale recompute job and spend figure; both now name
`fleetiq_20261124_213830_f6d360` and `273.19 GiB`. The gated tree was not touched: no script and no
SQL file changed, so the digests over it still hold.

## Billing slot swap, 2026-11-26 - FleetIQ linked

Daniel approved the swap on 2026-11-26. Verified output:

```
billingAccountName: billingAccounts/<billing-account-id>
billingEnabled: true
name: projects/fleetiq-analytics-2026/billingInfo
projectId: fleetiq-analytics-2026
```

An empty test project was unlinked first; the account held four projects between the two calls.
After the link, `gcloud billing projects list` showed five, with `fleetiq-analytics-2026`
among them.
`bq ls --project_id=fleetiq-analytics-2026` still returned `bench`, `bronze`, `gold`, `silver`.
Nothing was deleted.

M-01 PASS remains the verdict for the tree it signed. The billing link happened after the gate, so
the signed manifest and evidence are unchanged. The project is no longer in the sandbox: DML is
allowed, and usage above the free tier can bill. The link alone did not clear the sandbox's 60-day
defaults; D30 cleared `defaultTableExpirationMs` and `defaultPartitionExpirationMs` on all four
datasets and `expirationTime` on all eight objects. The 250 GiB
guard remains; month-to-date `273.19 GiB`, so every job still refuses until December. Data Studio can
now connect, but no report exists. The project-scoped budget has not been created.

## Budget and storage recheck, 2026-11-26

Daniel approved both. No BigQuery job ran; every figure is metadata or arithmetic on row bounds, not
a query result.

`fleetiq-guard` created (D31): 5 USD, calendar month, filter `projects/827696433055`, thresholds 0.5
and 1.0 current-spend plus 1.0 forecasted. Readback:

```
DISPLAY_NAME           UNITS  PROJECTS
fleetiq-guard-account  5
fleetiq-guard          5      ['projects/827696433055']
```

The create needs `CLOUDSDK_BILLING_QUOTA_PROJECT=fleetiq-analytics-2026`; the default quota project
`<operator-project>` has the Cloud Billing Budget API disabled and fails with `SERVICE_DISABLED`.

Storage recheck (D32). Measured `numBytes` per object on 2026-11-26: `bench.classification`
185,525,995; `bench.rule_fixture` 1,684; `gold.reject_summary` 401; `gold.build_facts` 42; the four
views report 0. Owned total **185,528,122 bytes = 176.93 MiB**. Gold marts are bounded by rows -
`zone_daily` at most 1,827 dates x 260 zones = 475,020, `zone_hour_profile` 43,680, `exec_daily`
1,827, `zone_dim` 260 - so at 100 bytes/row they add at most 0.05 GiB, landing M-02a near 0.22 GiB
against the 8 GiB bound. With M-02b's 5.87 GiB copy the total is about 6.1 GiB, under the 8 GiB bound
and the 10 GiB free tier.

Free tier verified on 2026-11-26 from Google's Free Tier page: 1 TiB of querying and 10 GiB of
storage per month, calculated per billing account. Month-to-date is 273.19 GiB; M-02a's ~92 GiB
estimate lands near 365 GiB, inside the 1 TiB tier. The 250 GiB guard is self-imposed and about four
times stricter than the tier; raising it is Daniel's decision and was not done. The other four
projects on the same billing account are not observable here, so the account-wide figure is unknown.

## M-02a - gold marts, 2026-11-26 build and 2026-12-03 gate

Executed under D33: the plan gate is `blocked` and bypassed by Daniel's name, so nothing here is
signed as plan-approved.

**Built 2026-11-26**, one `./scripts/build.ps1 -Phase gold`, `BUILD_EXIT=0`:

```
zone_dim 260 rows        exec_daily 1797 days      zone_daily 402813 rows
zone_hour_profile 42173 rows                        owned storage 220780820 B (0.21 GiB)
```

`zone_daily` is partitioned DAY on `service_date` and clustered on `zone_id`; `exec_daily` is
partitioned on `service_date`; `zone_dim` and `zone_hour_profile` carry neither, as the plan sets.
Three large CTAS billed `18,330.00 MiB` each. `zone_dim` first failed after 18,828 ms with
`division by zero: 1 / 0` because ids 56 and 103 are multi-part zones (D34); it now unions the parts
with `ST_UNION_AGG` before `ST_CENTROID` and still fails on a real name or borough conflict. Its
rebuild billed 10 MiB.

**Tests.** Six gold tests return zero rows. The oracle is the independent witness: one submission,
`GROUPING SETS`, both grains compared both ways. It billed `18,344.00 MiB`.

**Injection M7**, proved twice: `bench.tmp_zone_daily` held 402812 rows against `zone_daily`'s
402813, both reconciles went red on a 906-trip shortfall, exit 1; the copy was dropped and
`bq show` exited 2. An unknown `-Inject` exits 2.

**Evals and docs.** Four gold evals joined the set; 21 cases, 14 tests, discovery set-equal both
ways. `docs/model/erd.md` and `docs/model/dictionary.md` were written from live `bq show --schema`
and check both ways at 5/9/8/7 fields.

**The first full gate failed on the cap, not the data.** `test_gold_oracle` ran under the gate's
flat 2 GiB and BigQuery refused it:

```
Query exceeded limit for bytes billed: 2147483648. 19235078144 or higher required.
job fleetiq_20261202_193249_50654e FAILED  billed unknown  elapsed 6650 ms  cap 2 GiB
test test_gold_oracle ERROR
tests 13/14 evals 21/21 - FAIL (1)
```

The plan had always given the oracle 25 GiB; the gate was the only place still at 2. D35 makes the
cap follow the test: `$testCaps = @{ 'test_gold_oracle.sql' = 25 }`, everything else stays at
2 GiB. That fix raised one test to its planned figure - it did not lower a gate.

**Final gate, 2026-12-03**, `./scripts/gate.ps1`, capture `docs/evidence/m02a-final-gate.txt`:

```
stack digest at gate start - 5 script(s), 51 SQL file(s), manifest sha256 0bf081e47ec1c49c
discovery OK - 14 tests set-equal both ways, 21 evals set-equal across case list, manifest and directory
provenance OK - 35 executions, each proved by path, body hash, marker, clock and cap
stack digest at gate end - 5 script(s), 51 SQL file(s), manifest sha256 0bf081e47ec1c49c
stack OK - 5 script(s) and 51 SQL file(s) unchanged from start to end
tests 14/14 evals 21/21 - PASS
GATE_EXIT=0
```

229 lines, last line `GATE_EXIT=0`. In that capture the oracle answered from BigQuery cache
(`billed 0.00 MiB`, same body hash `8b56ec15b6c9`) because the identical body had run on the same
tables 22 minutes earlier (`fleetiq_20261203_005012_152374` then
`fleetiq_20261203_011302_dff38f`). The fresh scan is proved separately, cache off:

```
job fleetiq_20261203_005012_152374 ok  billed 18,344.00 MiB  elapsed 11265 ms  cap 25 GiB  sha256 8b56ec15b6c9
offending_rows
0
ORACLE_EXIT=0
```

(`docs/evidence/m02a-oracle-nocache.txt`.) Month-to-date read 20.51 GiB before that job; December
now stands at 39.28 GiB against the 250 GiB default, with no override set.

**Plan gate:** `blocked`, unchanged. `helm/plan-reviewer` (DeepSeek V4.1 Flash) REVISE;
`helm/plan-reviewer-sol` (GPT-6.2 Sol) REVISE twice; both `Escalate: yes`; three material findings
fixed, two deferred verbatim in `docs/decisions.md`. Execution ran under D33, recorded and not
waived.

**Review round 2 (2026-12-03).** A fresh-context reviewer returned FAIL on the milestone and two
High findings, both fixed here: the gate digest now covers `scripts/preflight.ps1` (five scripts,
not four), and the injection's cleanup check fails closed unless `bq show` itself says the table is
absent - any other error now proves nothing. That second check was superseded in round 3, below:
absence is now accepted only when `bq ls --format=json bench` succeeds and does not name
`tmp_zone_daily`, and an unreadable listing fails closed.

The re-run is green: `docs/evidence/m02a-final-gate.txt`, 229 lines, `tests 14/14 evals 21/21 -
PASS`, `GATE_EXIT=0`, `provenance OK - 35 executions`,
`stack OK - 5 script(s) and 51 SQL file(s) unchanged`, manifest `0bf081e47ec1c49c`. The injection
re-ran too: `docs/evidence/m02a-inject-gold-drop-zone.txt`, 37 lines, `INJECT_EXIT=1`, both
reconciles red, and `copy dropped: bq show reports no such table (exit 2)`.

**Review round 3 (2026-12-04).** The round-2 re-read came back FAIL with exactly one High still
open: the cleanup check's regex also accepted `Not found: Project project` and `The selected
configuration does not exist`, so a wrong project or a dead credential still passed as absence. The
fix drops the regex. Absence is proved only when `bq ls --format=json bench` succeeds and its
listing does not name `tmp_zone_daily`; an unreadable listing, or a listed table, sets `$unproven`
and exits 2. Only `scripts/gate.ps1` changed in the fix
(`669b94eb99bbca5c6040b52da2da059c39cc79266ed618decc22567a6a1c632d`); the other four script hashes
are unchanged.

Both captures re-ran on the new tree. `docs/evidence/m02a-final-gate.txt`, 229 lines,
`tests 14/14 evals 21/21 - PASS`, `GATE_EXIT=0`, `provenance OK - 35 executions`,
`stack OK - 5 script(s) and 51 SQL file(s) unchanged`, manifest
`88fff8d136dac9e2b49d922dc459f5123e86979b2aae2aafe7f3b2c6574e2d86`. The oracle again answered from
cache at `0.00 MiB`; the cache-off companion is unchanged (`fleetiq_20261203_005012_152374`,
`18,344.00 MiB`, 0 rows). `docs/evidence/m02a-inject-gold-drop-zone.txt` is 37 lines,
`INJECT_EXIT=1`, line 35 reading `inject gold-drop-zone -> copy dropped: the bench listing has no
tmp_zone_daily and bq show exited 2`.

Two round-2 low findings are closed with this record: A7 states the capture's real line count and
manifest instead of `229+ lines`, and the oracle's cache interval is written as 22m50s with both job
ids.

**Review round 3, second pass (2026-12-04).** The same reviewer's re-read failed the listing proof -
one High. `ConvertFrom-Json` on a non-list body such as `{}` yields one object with no properties,
so `$_.tableReference.tableId` is `$null`, `@($null) -notcontains 'tmp_zone_daily'` is true, and the
run prints "copy dropped". Any successful command whose output is not a real listing could fake
absence. `scripts/gate.ps1` now proves absence with a metadata count: `SELECT COUNT(*) FROM
INFORMATION_SCHEMA.TABLES WHERE table_name = 'tmp_zone_daily'` must return 0, `bq show` must also
fail, and the two must agree; any other answer or error fails closed. The captures above predate this
change and are stale - the gate and the injection must be re-run on the new tree, then the same
reviewer re-reads. **Superseded by the third pass below:** both captures now exist on the fixed tree,
and the proof gained the two witness tables and the echoed probe text.

Month-to-date in the gate read 40.13 GiB, up from 39.28 at round 2. The 0.85 GiB is gate-journal
billing: 700 MiB in the gate (35 executions x 20 MiB metadata check) and 171 MiB in the injection
(10 jobs), 871 MiB = 0.8506 GiB - not new marts. A single 10 MiB metadata probe was run outside the
ledger on 2026-12-04 to confirm the view's column name (`table_name`), so the ledger is short by
that amount.

Round 3's verdict is not in: the probe fix must be re-run on the gate and the injection, then the
same reviewer re-reads. The plan gate stays `blocked` under D33.

**Review round 3, third pass (2026-12-04).** The second pass's fix still rested on a bare count:
`SELECT COUNT(*) ... table_name = 'tmp_zone_daily'` reads 0 both when the table is gone and when the
view cannot see `bench` at all, so a dead credential or a wrong project could pass as absence. The
probe now returns one formatted row over `bench.INFORMATION_SCHEMA.TABLES` -
`FORMAT('scratch=%d witnesses=%d', COUNTIF(table_name = 'tmp_zone_daily'),
COUNTIF(table_name IN ('classification', 'rule_fixture')))` (`scripts/gate.ps1:489-524`). Absence
counts only when the text is exactly `scratch=0 witnesses=2` - zero scratch with both `bench` witness
tables answering - and `bq show` also fails. A `bq show` that still returns the table means the copy
outlived the drop, not that absence was proved; a witness count other than 2, any other text or any
error sets `$unproven` and exits 2. The pass line echoes the raw probe text, so the capture carries
the proof. Only `scripts/gate.ps1` changed
(`d1b1e9ca1ac54b672879fbe709127d734e8409795519c404f22bc41e0747bc57`); the other four script hashes
are unchanged.

Both captures re-ran on the new tree. `docs/evidence/m02a-final-gate.txt`, 229 lines,
`tests 14/14 evals 21/21 - PASS`, `GATE_EXIT=0`, `provenance OK - 35 executions`,
`stack OK - 5 script(s) and 51 SQL file(s) unchanged`, manifest
`6d2fce7e9caad0aec0d79adc2e11675ff70773a78026370b405137fc6a3a3fd1`. The injection capture
`docs/evidence/m02a-inject-gold-drop-zone.txt` is 42 lines, `INJECT_EXIT=1`, line 40 reading
`inject gold-drop-zone -> copy dropped: the metadata probe returned 'scratch=0 witnesses=2' and bq
show exited 2`.

Month-to-date in the gate read 42.08 GiB, up from 39.28 at round 2. The 2026-12-04 ledger holds 256
rows totalling 2.81 GiB, and two 10 MiB metadata probes ran outside it; the rise to 42.08 GiB is the
re-run captures within the guard's 0.02 GiB rounding - not new marts.

Round 3's verdict is not in: the same reviewer re-reads the new captures next. The plan gate stays
`blocked` under D33, and nothing is committed.

**Independent execution and round-4 verdict (2026-12-04).** A separate session, not the author,
re-ran both captures on the same tree. `docs/evidence/m02a-independent-gate.txt`, 229 lines,
`GATE_EXIT=0`, `tests 14/14 evals 21/21 - PASS`, `provenance OK - 35 executions`, manifest digest
`6d2fce7e9caad0ae` at gate start and gate end; apart from job ids, clocks and month-to-date readings
it matches `m02a-final-gate.txt` line for line. `docs/evidence/m02a-independent-inject.txt`, 42
lines, `INJECT_EXIT=1`: the copy held 402812 rows, both reconciles went red short by 906 trips each
(59808 vs 58902 on 2021-03-02; 8437322 vs 8436416 on zone 132), and line 40 reads `copy dropped: the
metadata probe returned 'scratch=0 witnesses=2' and bq show exited 2`.

The first injection attempt died of an OpenCode server restart after both reconciles and before the
`finally` at `scripts/gate.ps1:489`. Its capture lost the exit line and `bench.tmp_zone_daily`
survived: `numBytes` 32,001,891 over 402,812 rows. Daniel approved the cleanup; the re-run's
`CREATE OR REPLACE` overwrote the orphan and the same `finally` dropped it, and `bq show` now exits 2
with `Not found: Table fleetiq-analytics-2026:bench.tmp_zone_daily`.

Month-to-date rose 42.08 to 43.12 GiB across the independent runs. The completed gate billed 700 MiB
over 70 ledger rows and the completed injection 201 MiB over 12; the remaining ~164 MiB is the killed
attempt, which paid for both reconciles and the copy but never reached cleanup.

**Round 4 verdict: UNPROVEN, no defect.** The reviewer re-checked all 56 hashes, both independent
captures against the author's, 40 job ids against the ledger, HEAD unchanged (`e5a5ae2`, `24227f1`)
and nothing staged. It withheld PASS because it cannot execute and no novel holdout ran. Residuals,
quote-level: "The successful rerun proves cleanup after normal completion, not cleanup after process
death"; `Holdout: not run`, because the independent injection repeats the existing M7 case. Door:
two-way for the patch; billed bytes are irreversible.

Harness note: an OpenCode server restart killed ./scripts/gate.ps1 -Inject gold-drop-zone after both reconciles and before the finally at scripts/gate.ps1:489, losing the capture and leaving bench.tmp_zone_daily (~32 MB); the re-run's CREATE OR REPLACE and finally recovered it, no fix available.

The plan gate stays `blocked` under D33, so nothing here is plan-approved. Commit, publish and the
next milestone are not authorized; the close decision is Daniel's.

## M-02a close (2026-12-04)

Daniel closed M-02a as UNPROVEN, no defect, on the round-4 verdict. A non-author session re-ran the
gate and the injection on the same tree, and both captures matched the author's:
`docs/evidence/m02a-independent-gate.txt` (229 lines, `GATE_EXIT=0`, digest `6d2fce7e9caad0ae`) and
`docs/evidence/m02a-independent-inject.txt` (42 lines, `INJECT_EXIT=1`).

The residual the reviewer named stands recorded: cleanup after process death is unproven, and no novel
holdout ran. The plan gate stays `blocked` under D33, so M-02 remains unsigned as PASS.

## Closed detail from NOW.md, 2026-12-05

`NOW.md` was cut to the open items on 2026-12-05; this is the detail it carried, moved unchanged.

### M-03 portfolio case study, 2026-12-05

M-03 (portfolio case study) is **PASS - GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-12-05**, scoped
confirmation of the corrections on the final tree after two FAIL rounds (9 findings, then headline
arithmetic). Delivery is `site/index.html`, one self-contained page fed by `site/data/exec.json`
(1,797 rows), with the extract query at `sql/exports/exec_daily_extract.sql`. Every figure on the
page reconciles to `evals/cases.psd1`. The page sums accepted trips, not riders. Uncommitted.

### M-02c docs, 2026-12-04

M-02c closed to docs only: `docs/looker/01-executive-command-center.md` and
`docs/looker/02-geographic-demand-intelligence.md`. PASS — `helm/shipwright-reviewer-flash`
(DeepSeek V4.1 Flash), 2026-12-04. The two docs, the plan, the ledger and this NOW line are committed as `e709064`; `sql/_rendered/bench/` stays untracked by Daniel's call. Canvas is **NOT BUILT** in all three looker docs (D38): the Data Studio build was abandoned 2026-12-05;
M-02a remains **UNPROVEN, no defect** and `bench PASS` remains withheld by D37. The research topic
was folded in on 2026-12-04 — intent at `docs/product/intent.md`, the two screen drafts at
`docs/design/`, the Makkook comparison at `docs/product/source/2026-11-24-vs-makkook.md`;
`research/FleetIQ/` is now a pointer only.

### M-01 foundation, 2026-11-24

M-01 (foundation checkpoint) is **PASS - GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-11-24.**
Door: two-way - the billing link is reversible; publish is not authorized. Billing was linked after
the signoff (D29), so the sandbox no longer applies.

### M-02a gold marts, 2026-11-26 build and 2026-12-03 gate

M-02a runs under Daniel's named bypass (D33): its plan gate is **`blocked`** and was never cleared
by review, so nothing here is signed as plan-approved. Built 2026-11-26, gated 2026-12-03. Four gold
marts: `zone_dim` 260, `exec_daily` 1,797, `zone_daily` 402,813, `zone_hour_profile` 42,173 rows;
owned storage 220,780,820 B. Round 4 closed it **UNPROVEN, no defect**: an independent session's
captures matched the author's. Absence is proved by a metadata count with two witnesses,
`scratch=0 witnesses=2`, corroborated by a failing `bq show`; a bare 0 cannot tell a dropped table
from a blind view. Captures `m02a-final-gate.txt` (229 lines, `GATE_EXIT=0`, manifest
`6d2fce7e9caad0ae`) and `m02a-independent-gate.txt` (same digest, 14/14 and 21/21).

### M-02b benchmark, 2026-12-04

**M-02b measured 2026-12-04.** Month `2019-05` chosen at run time (7,359 rows); twin 402,813 rows /
32,001,965 B with a three-hour expiration, dropped and proved absent in the same run. Arms returned
7,359 rows and fare `100,750,731.24` each; arm B processed 176,616 B against A's 9,667,512 B (54.7x
fewer, 31 partitions), while both billed the 10 MiB per-job minimum. Report:
`docs/costs/benchmark.md`; capture: `docs/evidence/m02b-bench.txt`. **`bench PASS` is withheld**:
the refusal probe was rejected before execution with no `totalBytesBilled`, is charged its 1 MiB
cap by ruling, and its spend stays unverified (D37). The measurement PASS is the arms; no defect
claimed. **Closed 2026-12-04**: `shipwright-reviewer` (GPT-6.2 Sol) PASS on the measurement record,
door two-way; the withheld line stands.

### Spend, December 2026

Spend: December month-to-date **45.14 GiB** of the 250 GiB default guard, at the last guard in
`docs/evidence/m02b-gate-2.txt`; no ceiling override is set. M-02b's benchmark snapshot was
**719 MiB of its 2,048 MiB** at its cutoff, the witness job `fleetiq_20261204_045039_0ed56c`
(507 through B4 + 212 for the final run). The ledger now holds **184 rows** from `03:11`; the two
gate runs that followed are outside the slice. The `02:12` inline row is M-02a evidence. Older rows
stand: the first gate added 700 MiB over 70 rows and its injection 201 MiB over 12, with ~164 MiB
the killed first attempt; sandbox defaults cleared 2026-11-26 (D30).

### Build sheet review, 2026-12-04

Build sheet review: `shipwright-reviewer-flash` REVISE twice - the `2019-05` witness credited with
a volume check the benchmark cannot supply, then one leftover row carrying the same claim. Both
fixed; the final row was checked by direct read, not by a third review. Other checks passed:
counters, project id, nine fields, cap quote, spec files byte-identical to HEAD.

### Gate record

- Plan gate **`blocked`**: REVISE x3 at the default tier, REVISE x3 at Sol then a usage limit;
  revision 4 final by Helm's steer. Not waived.
- M-02a plan gate **`blocked`**: REVISE once (DeepSeek V4.1 Flash), twice (GPT-6.2 Sol); three
  material findings fixed, two deferred in `docs/decisions.md`. Execution is D33, not approval.
- M-01 milestone: **PASS - GPT-6.2 Sol, 2026-11-24**, after three FAIL rounds.
- M-02a milestone: rounds 1-3 FAIL (fixed and re-proved); **round 4 UNPROVEN, no defect**.
- M-02b milestone: **PASS - GPT-6.2 Sol, 2026-12-04**, measurement record only, door two-way;
  `bench PASS` withheld by D37. Report review: one REVISE, three findings, all fixed.

### Verified (2026-12-04)

- Marts, `BUILD_EXIT=0` 2026-11-26: 260 / 1797 / 402813 / 42173; owned 220,780,820 B. `zone_daily`
  is DAY-partitioned on `service_date` and clustered on `zone_id`; `exec_daily` partitioned;
  `zone_dim` and `zone_hour_profile` neither.
- Six gold tests return zero rows, including the oracle, matched two-way; cache-off scan
  `18,344.00 MiB`, cap 25 GiB, 0 rows.
- M7 injection `m02a-inject-gold-drop-zone.txt`: `INJECT_EXIT=1`, cleanup fails closed unless the
  count is exactly `scratch=0 witnesses=2` and `bq show` also fails.
- Four gold evals; 21 cases, 14 tests, discovery set-equal both ways.
- `scripts/preflight.ps1` 16/16; inventory `185,528,122` B before the marts. Gate caps follow each
  test: oracle 25 GiB, all others 2 GiB (D35).
- `docs/model/{erd,dictionary}.md` match live schema both ways (5/9/8/7 fields), in schema order.

### Verified (2026-11-24, M-01)

- `bronze_rows,silver_rows,reject_rows,identity_holds` = `279279726,272085511,7194215,true`.
- Seven counters sum to `7194215`; anchor eval `1282`; boundary holdout
  `21600000000,accepted` / `21600000001,reject_out_of_range_timestamp`.
- Guard self-test 17/17; ten shim refusals at `payload calls 0`; eight gate injections refuse.

### Evidence

- `docs/evidence/m02a-final-gate.txt` - 229 lines, `GATE_EXIT=0`, manifest `6d2fce7e9caad0ae`.
- `docs/evidence/m02a-oracle-nocache.txt` - cache-off, 0 rows, `18,344.00 MiB`.
- `docs/evidence/m02a-inject-gold-drop-zone.txt` - 42 lines, `INJECT_EXIT=1`, witness count echoed.
- `docs/evidence/m02a-independent-gate.txt` - separate session, same digest, `GATE_EXIT=0`.
- `docs/evidence/m02a-independent-inject.txt` - 42 lines, `INJECT_EXIT=1`, reconciles short by 906.
- `docs/evidence/m02b-bench.txt` - full `-Run`, all measurements green, exit 2 on withheld PASS.
- `docs/evidence/m02b-gate-1.txt` - first gate run, renamed; no exit code captured.
- `docs/evidence/m02b-gate-2.txt` - `GATE_EXIT=0`, `tests 14/14 evals 21/21 - PASS`, 53 SQL files.
- `docs/evidence/sql-manifest.txt` - `6d2fce7e9caad0aec0d79adc2e11675ff70773a78026370b405137fc6a3a3fd1`.

### Tree and cost

- Live objects: three `bronze`/`silver` views; `gold.reject_summary`, `gold.build_facts`,
  `gold.zone_dim`, `gold.exec_daily`, `gold.zone_daily`, `gold.zone_hour_profile`;
  `bench.classification` (0.20 GiB), `bench.rule_fixture`, `bench.fixture_classified`.
- Scripts `scripts/{setup,preflight,bq,build,gate,guard-attack}.ps1`; `sql/` 51 files; evals 21.
- Git: two pre-existing commits `24227f1`, `e5a5ae2`; nothing staged, committed or published.
