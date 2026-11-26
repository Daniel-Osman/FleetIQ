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
  discovery returned no test files under C:\Users\daniel\AppData\Local\Temp\fleetiq_no_tests_ffab3a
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

One commit exists, `24227f1` "index: add the map line" (2026-11-23 22:20 +0200), adding `NOW.md`
only. It is not ours; it is left as it is — not amended, squashed or reset. No commit, push or
publish was made by this work.

### Still unproven

S3's project-scoped budget: refused with `INVALID_ARGUMENT` while the project is unlinked, so
`sql/00_setup/budget.json` does not exist. S2's `billingEnabled: true` is unmet by decision, not by
defect. The plan-review gate has no CLEAR at either tier and is `blocked` on a provider usage limit;
it stays `blocked`, and the milestone PASS does not waive it.

## M-01 signoff, 2026-11-24 - PASS (GPT-6.2 Sol)

**Verdict: M-01 PASS — GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-11-24.**

Door, in substance: **two-way for the sandbox checkpoint.** The work is reversible and touches no
billing link, no credential and no published surface. Billing is not authorized, publish is not
authorized, and M-02 is not authorized.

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
