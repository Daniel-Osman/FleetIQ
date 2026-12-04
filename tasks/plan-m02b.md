# Plan - M-02b: partition pruning, measured

**NOT APPROVED. No job may run until Daniel says so.** Roadmap `tasks/plan-m02.md`; slice 2 of 3.
M-02a was closed 2026-12-04 as **UNPROVEN, no defect** - not a PASS - so this slice waits on two
authorisations (below) and on Daniel's word. One review round has run: `helm/plan-reviewer-sol`
returned REVISE on 2026-12-04. **This is the one permitted revision.** No query has been submitted for
this slice: nothing below is measured, except the facts it cites.

## Facts

- `gold.zone_daily` 402,813 rows, **`PARTITION BY service_date`**, clustered `zone_id`;
  `gold.exec_daily` 1,797 rows, partitioned; `gold.zone_hour_profile` 42,173 and `gold.zone_dim` 260,
  neither partitioned (NOW.md, verified 2026-12-04).
- Four gold marts own **220,780,820 B (0.21 GiB)** today; `bench.classification` is 0.20 GiB; the free
  tier allows **10 GiB** of storage (D32). A whole-mart twin roughly doubles owned storage for the
  length of the run, and stays far under both the 10 GiB tier and the 8 GiB bound.
- December month-to-date is **43.12 GiB of the 250 GiB guard**; no `FLEETIQ_MTD_CEILING_GIB` override
  is set. The slice's **2 GiB** allowance puts December at most at 45.12 GiB, below one five-hundredth
  of the 1 TiB free tier (D32).
- BigQuery bills a **10 MiB floor** per query, so 2 GiB buys at most 204 jobs. This slice makes
  **seven wrapper calls, up to fourteen jobs**: `bq.ps1` runs a billable guard query under its own
  100 MiB cap before every target.
- `bq.ps1` reads `bytes_processed` and `bytes_billed` from `bq show -j` and writes one ledger row per
  job on both paths (D17). `gate.ps1:487-524` is the cleanup proof this plan copies, including its
  witness count.

## Corrected premise

The roadmap assumed an unpartitioned mart and a partitioned copy. The build shipped the opposite, and
this plan states it before it measures anything:

- `gold.zone_daily` and `gold.exec_daily` are already `PARTITION BY service_date`.
- `gold.zone_hour_profile` and `gold.zone_dim` are not partitioned. Neither is in this benchmark.

So the twin is the **unpartitioned copy**, `bench.zone_daily_unpartitioned`: built for the benchmark,
dropped in the same run. The claim under test is the one that still needs evidence - that pruning on
the mart as built narrows the scan to one month, and what that narrowing costs.

## Population - one month, chosen at run time

No month is written into this plan or into any file. One selection query picks it:

```sql
SELECT FORMAT_DATE('%Y-%m', service_date) AS month,
       CAST(MIN(service_date) AS STRING) AS first_day,
       CAST(MAX(service_date) AS STRING) AS last_day,
       COUNT(*) AS trip_rows
FROM `fleetiq-analytics-2026.gold.zone_daily`
GROUP BY month
ORDER BY trip_rows DESC, month
LIMIT 1
```

Cap **32 MiB**; the expected bill is the 10 MiB floor, and the margin covers one column read across
every partition. The month with the most rows wins; ties break on month ascending, so two runs cannot
disagree. `first_day` and `last_day` come from the data, never from constructing a month boundary:
`2017-12-31` is a real service date - a `2018-01-01 00:30+00` pickup lands there in New York, as
`sql/gold/gold_exec_daily.sql` states and `sql/tests/test_gold_oracle.sql` proves - and the predicate
must be able to name it.

The selection must return **exactly one well-formed row**: `month` matching `^\d{4}-(0[1-9]|1[0-2])$`,
`first_day` and `last_day` parsing as dates inside that month with `first_day <= last_day`, and
`trip_rows` a positive integer. The month, its row count, both days and the selection job id are printed and
recorded **before either arm runs**. Anything else refuses.

## The twin

`sql/bench/bench_copy.sql`:

```sql
CREATE TABLE `fleetiq-analytics-2026.bench.zone_daily_unpartitioned`
OPTIONS (expiration_timestamp = TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 3 HOUR))
AS SELECT * FROM `fleetiq-analytics-2026.gold.zone_daily`
```

A CTAS produces an unpartitioned table, so the copy is the twin: same columns, same rows, no partition
metadata. No `WHERE` - the twin holds the whole mart, or the comparison measures table size instead of
pruning.

- **Dead-man switch.** `finally` cannot run if the process dies - a closed terminal, a reboot, a killed
  `pwsh`. Without the expiration the twin would sit in `bench` at full size until someone noticed. The
  table-level `expiration_timestamp` removes it three hours after creation. It does not replace the
  same-run DROP; it covers the case the DROP cannot. It is table-scoped and leaves the dataset defaults
  clear (D30).
- `CREATE TABLE`, not `CREATE OR REPLACE`: a twin already present refuses the run before the build and
  is **not** dropped. A leftover is Daniel's to clear, not this script's.
- **Ownership flag.** Set only when this run's CREATE reports `DONE` and `bq show` returns the table.
  A CREATE whose outcome cannot be read - no job id, a non-zero exit without a `DONE` job, an
  unreadable job - is `unproven`: the run drops nothing, says so, and the expiration is what clears
  the table.
- **Before the CTAS:** a fresh metadata inventory of the four datasets (any unreadable list or
  `numBytes` refuses), the projected twin bytes - `gold.zone_daily`'s `numBytes` read by
  `bq show --format=json`, metadata and not a query, so it is free and uncapped (`TABLE_STORAGE`
  returned Access Denied on 2026-12-04; its 32 MiB projection query is gone) - and the arithmetic
  `owned + projected + 0.5 GiB <= 8 GiB`, printed. `preflight.ps1` then runs **after** the build as
  the second, independent check: it counts the twin because the twin is an object in `bench`, and a
  refusal there still drops.
- **After the build:** the twin's `numRows` equals `gold.zone_daily`'s, its schema fields equal gold's
  in name, type and order, its `type` is `TABLE`, it carries no `timePartitioning`, and its
  `expirationTime` is about three hours ahead. Asserted, not assumed.

## Arms

One predicate, written once and rendered into both statements:
`service_date BETWEEN DATE '<first_day>' AND DATE '<last_day>'`.

| Arm | Reads | Target cap | Must show |
|---|---|---|---|
| A | `bench.zone_daily_unpartitioned` | 128 MiB | the whole twin scanned; one referenced table; cache off |
| B | `gold.zone_daily` | 128 MiB | partition count positive and no larger than the month's day span; strictly fewer processed bytes than arm A |

- Both run with `--nouse_cache` (`bq.ps1 -NoCache`), so a warm cache cannot make arm B look cheap.
- Both return `COUNT(*)` and `SUM(gross_fare)`. The counts must be positive, equal to each other and
  equal to the selection's row count; the sums must be non-null and exactly equal. A disagreement or
  a missing value fails the slice - a pruned arm that reads fewer rows than the twin has gone wrong,
  not fast.
- Job metadata is read back per arm and asserted: `useQueryCache` is `false` (absent fails, because
  absent means default true), `maximumBytesBilled` equals the declared cap, exactly one
  `referencedTable` and it is the table the arm claims, and `totalBytesProcessed`, `totalBytesBilled`
  and `totalSlotMs` are typed integers. A missing number fails.
- Arm B's `totalPartitionsProcessed` is positive and no larger than the month's day span; its
  `totalBytesProcessed` is strictly fewer than arm A's. Both are quoted in the report.

## Refusal proof

`-MaxBytes 1048576`. One real scan, not `SELECT 1` (`SELECT 1` bills nothing and passes under any
cap): arm B's statement again, at **1,048,576 bytes**.

The pass is three facts together: exit **1**; `bq show -j` reporting
`configuration.query.maximumBytesBilled = 1048576`; and the text
`Query exceeded limit for bytes billed: 1048576`. A guard refusal (exit 2, no job id) or any other
error is a failed probe, not a proof. The same byte value appears in three places - the admission
arithmetic, `--maximum_bytes_billed`, and the read-back comparison - the equality the gate itself
applies (D25).

The failed job's billed bytes are read from `bq show -j`. If the number is absent after `bq.ps1`'s
retries, the job is charged its full cap and the spend is unverified, which withholds PASS.

## Drop proof - the shape of `gate.ps1:487-524`

`finally` runs `DROP TABLE IF EXISTS ...bench.zone_daily_unpartitioned` on every path, then proves
absence in a **fresh, cache-off witness job**, not by parsing command output:

```sql
SELECT FORMAT('scratch=%d witnesses=%d',
              COUNTIF(table_name = 'zone_daily_unpartitioned'),
              COUNTIF(table_name IN ('classification', 'rule_fixture')))
FROM `fleetiq-analytics-2026.bench.INFORMATION_SCHEMA.TABLES`
```

- Exactly `scratch=0 witnesses=2` passes. `bench.classification` and `bench.rule_fixture` are the
  witnesses: a bare zero cannot tell a dropped table from a view that cannot see `bench` at all.
- `bq show --format=json --project_id=fleetiq-analytics-2026 bench.zone_daily_unpartitioned` must
  **print** `Not found: Table fleetiq-analytics-2026:bench.zone_daily_unpartitioned`, wrapped or not
  (the live text is `BigQuery error in show operation: Not found: Table fleetiq-
  analytics-2026:bench.zone_daily_unpartitioned`). `bq` here does not print a location clause, so the
  check matches the table identity after whitespace normalisation; the 2026-12-04 capture is
  `docs/evidence/m02b-bench.txt`. Exit **2** corroborates; it is not the proof.
- A bare zero, a witness count other than 2, a failed probe, a `bq show` that still returns the table,
  or any other error text exits **2**. The pass line echoes the probe text, as M7 does.
- The twin's recorded `expirationTime` is quoted before the drop, so the dead-man switch is evidenced
  on the happy path too.

## Steps

| # | Step | Files | Acceptance |
|---|---|---|---|
| B1 | Cap plumbing, then selection | `scripts/bq.ps1`, `scripts/bench.ps1` | `-MaxBytes` positive, exclusive with an explicit `-MaxGiB`, legacy callers unchanged; `bq.ps1 guard` passes with the new cap cases; one well-formed month row at 32 MiB, recorded before any other job |
| B2 | Admission, then the twin | `sql/bench/bench_copy.sql`, `scripts/bench.ps1` | pre-CTAS inventory + projection + `<= 8 GiB` printed; twin created with the 3-hour expiration; row count, schema and lack of partitioning asserted; post-build preflight names it |
| B3 | Arms A and B, cache off | `scripts/bench.ps1`, `sql/_rendered/bench/` | counts and sums agree with each other and the selection; per-arm metadata asserted; B's partitions bounded and its bytes strictly below A's; the run's byte budget exercised |
| B4 | Refusal probe and the plumbing's end-to-end proof | `scripts/bq.ps1`, `scripts/bench.ps1` | exit 1 at exactly 1,048,576 bytes, job id quoted, cap and refusal text in the job; `bench.ps1 -Attack` proves guard fee and cleanup reserve with a shim, 0 bytes |
| B5 | Drop and the two absence proofs | `scripts/bench.ps1`, `docs/evidence/m02b-bench.txt` | `scratch=0 witnesses=2` in a cache-off job; `bq show` prints the not-found text; pass line echoes the probe |
| B6 | Report, after the run | `docs/costs/benchmark.md` | arm table, partial-coverage section, and the paragraph on what did not improve |

Every statement is routed through `scripts/bq.ps1` with a cap and gets one ledger row. `bench_copy.sql`
is tracked and run by path; the per-run statements and the probes are rendered into
`sql/_rendered/bench/` (the existing generated tree, outside the D25 manifest) and submitted by path,
so each ledger row names a file and a hash rather than `inline`. No inline SQL in a shell command.

## Spend - 2 GiB, guard and target together

Allowance **2 GiB** billed for the slice. The 1 GiB of the first revision cannot hold this run: seven
wrapper calls start up to fourteen jobs, and the guards alone reserve 100 MiB each - 700 MiB before a
target is counted. Against 43.12 GiB of a 250 GiB guard, the extra GiB is 0.4% of the guard and below
one five-hundredth of the free tier (D32); expected spend is a fraction of it.

| Wrapper call | Target cap | Guard cap | Reserved per call |
|---|---|---|---|
| selection | 32 MiB | 100 MiB | 132 MiB |
| twin build | 256 MiB | 100 MiB | 356 MiB |
| arm A | 128 MiB | 100 MiB | 228 MiB |
| arm B | 128 MiB | 100 MiB | 228 MiB |
| refusal probe | 1 MiB | 100 MiB | 101 MiB |
| drop | 16 MiB | 100 MiB | 116 MiB |
| witness probe | 16 MiB | 100 MiB | 116 MiB |

- **Worst case 1,277 MiB of 2,048.** Under the allowance by 771 MiB. If any cap changes, this
  arithmetic is redone and the sum must stay under 2 GiB or the caps change. The admission projection
  is `bq show` metadata, not a query: it reserves and bills nothing, so the seven calls above are the
  whole worst case (the 32 MiB projection query is gone; one guard-plus-target call, the twin build,
  is still the largest at 356 MiB).
- **Cleanup reserve: 256 MiB, held back before the twin is built.** The twin and the arms may never
  spend it; only the drop and the witness proof may (116 + 116 = 232 MiB, 24 MiB slack). Everything
  else draws on the other 1,792 MiB, and the four pre-cleanup calls reserve 1,045 MiB of it.
- Each call's reservation is checked **before submission**: guard cap + target cap, clamped to the
  line it draws on. A call whose 100 MiB guard alone does not fit the remainder is not made. The
  reservation is a ceiling; `bq.ps1`'s own guard then checks the target against the project ceiling.
- Expected bill: two full scans of the mart (the copy, then arm A) plus the 10 MiB floor on up to
  fourteen jobs - of the order of 0.4 GiB. That is an estimate, not a measurement; the report quotes
  what was billed.
- Billing is read per job from `bq show -j`, the guard's included, whose id `bq.ps1` now prints. A job
  whose number does not read is charged its **full cap**, never zero (D17). If any job's number still
  does not read at the end, the spend is unverified and the run **withholds PASS**.
- The guard stays the project one: 43.12 GiB of 250 GiB, no override. A second run needs Daniel's
  word; the script has no `-Force`.

## Cap plumbing - `-MaxBytes`

`bq.ps1` takes `-MaxGiB`, an integer, and `-MaxGiB 0` means no limit to BigQuery, so a 1 MiB or 32 MiB
cap cannot be expressed today. One interface, named:

- `-MaxBytes` as a **positive integer**; 0, negative and non-numeric refuse.
- Mutually exclusive with an **explicit** `-MaxGiB`: both on one call refuses, and the legacy default
  (1 GiB when neither is given) is unchanged, so every existing caller behaves as it does today.
- The same guard arithmetic, the same ledger row and the same provenance marker; `cap_bytes` in the
  ledger records the byte value.
- `bq.ps1` prints `guard job <id>`, so the caller can charge the guard's actual bill.

Proof of the plumbing itself, in three layers:

1. **Offline unit tests.** `bq.ps1 guard` gains cap parsing (0, negative, garbage, both flags, the
   byte arithmetic at the boundary) and `bench.ps1 -SelfTest` gains the budget arithmetic, including
   the cleanup reserve and the missing-number-charged-at-cap case. No `bq` call, 0 bytes.
2. **Stubbed-wrapper integration.** `bench.ps1 -Attack` puts the `guard-attack.ps1` shim first on PATH
   with a throwaway ledger, and proves: the guard fee is charged to the budget, the twin and arms
   cannot reach the cleanup reserve, and a job whose billed bytes do not read is charged its cap and
   withholds PASS. No BigQuery call, 0 bytes.
3. **One authorised end-to-end run.** The slice run itself: the refusal at 1,048,576 bytes with its
   job id, and the same-run absence evidence. It is the spend already counted above; verification
   adds no separate query budget, and a repeat run is a second run needing Daniel's word.

`bq.ps1` and `bench.ps1` are digested by the gate (D25), so both hashes re-freeze and the gate prints
both snapshots.

## Writes

`scripts/bq.ps1` (the byte cap and the guard job line), `scripts/bench.ps1` (new),
`sql/bench/bench_copy.sql` (new), statements rendered at run time under `sql/_rendered/bench/`,
`docs/costs/benchmark.md` (new, after the run), `docs/evidence/m02b-bench.txt` (the capture),
ledger rows in `docs/costs/run-log.csv`, and the M-02b rows in `tasks/todo.md`. Nothing else in this
repo is written.

## Authorisations

Two, both Daniel's, before any job:

1. **The `bq.ps1` change.** `-MaxBytes` plus the `guard job` line on a gated script; D25's digest
   re-freezes.
2. **The start.** Proceeding from M-02a's **UNPROVEN, no defect** close rather than a PASS. The
   roadmap says M-02b starts after M-02a PASS; that line is met by Daniel's decision, not by a
   reviewer verdict, and this plan says so instead of implying otherwise.

## Partial coverage of spec criterion 6

`docs/specs/SPEC-data-foundation.md:137-138` asks `docs/costs/benchmark.md` to show **naive vs
partitioned+clustered vs pre-aggregated**, with bytes and elapsed. This slice measures two of the
three:

| Arm in criterion 6 | In this slice |
|---|---|
| naive (unpartitioned) | arm A, the `bench` twin |
| partitioned + clustered | arm B, `gold.zone_daily`, though the date predicate exercises partitioning only - clustering on `zone_id` is not tested |
| pre-aggregated | **not measured**. `scale-benchmark` (M3) owns the full three-way report (`docs/specs/SPEC-map.md:19,33-34`) |

The criterion is **partly covered**, and this plan does not claim it is met. The disposition is
Daniel's, as open question 1.

## Acceptance

```powershell
./scripts/preflight.ps1 -SelfTest
./scripts/preflight.ps1
./scripts/bq.ps1 guard
./scripts/bench.ps1 -SelfTest
./scripts/bench.ps1 -Attack
./scripts/bench.ps1 *> docs/evidence/m02b-bench.txt
$LASTEXITCODE                            # 0
```

The run exits 0 only when every one of these holds, each read as a typed value:

1. Selection: exactly one row; `month` well formed; both days parse, fall inside the month, and are
   ordered; `trip_rows` positive; month, days, trip_rows and job id recorded before the next job.
2. Admission: fresh inventory; `owned + projected twin + 0.5 GiB <= 8 GiB` printed and true.
3. Twin: `numRows` equals gold's; schema equal field for field; `type=TABLE`; no `timePartitioning`;
   `expirationTime` about three hours out.
4. Both arms: counts positive, equal to each other and to the selection's rows; `SUM(gross_fare)`
   non-null and exactly equal; `useQueryCache=false`; `maximumBytesBilled` equal to the declared cap;
   exactly one `referencedTable`, the one named; processed, billed and slot ms as typed integers.
5. Arm B: `totalPartitionsProcessed` positive and no larger than the month's day span; processed bytes
   strictly fewer than arm A's.
6. Refusal: exit 1; job id; `maximumBytesBilled=1048576` and the cap-refusal text in the job, not a
   guard refusal and not another error.
7. Drop: `scratch=0 witnesses=2` from a cache-off job; `bq show` printing the exact not-found text;
   the pass line echoing the probe.
8. Spend: every job charged at its cap until its number is read; total `<= 2048 MiB`; any number still
   missing at the end withholds PASS.

Expected lines: `preflight self-test OK`; `guard self-test OK`; `bench self-test OK`;
`bench attack OK`; `selection <yyyy-mm> <n> rows <first>..<last> job=<id> OK`;
`admission owned=<n> B twin<=<n> B OK`; `twin <n> rows schema matches unpartitioned exp=<ts> OK`;
`arms agree rows=<n> fare=<sum> OK`; `pruning partitions=<k> <= <days> OK, bytes < arm A OK`;
`refusal exit=1 cap=1048576 job=<id> OK`; `scratch=0 witnesses=2 job=<id> OK`;
`bq show: Not found ... OK`; `spend <x> MiB <= 2048 MiB verified OK`; `bench PASS`.

`docs/costs/benchmark.md` carries the arm table - arm, bytes processed, bytes billed, slot ms, result -
the partial-coverage section above, and the paragraph on what did not improve: at least that the twin
costs storage while it exists and a scan to build, and that pruning pays only on filtered reads, which
is what the two byte counts show. No claim that a full scan costs the same either way is made until it
is measured.

## Gate

Risk path: **money and data**. Reviewed by `plan-reviewer-sol` with `Escalate: yes`; **REVISE**,
2026-12-04. This is the one permitted revision and it goes to Daniel - there is no second round.
Nothing runs before his word and both authorisations: no selection query, no preflight, no CTAS.

## Out of scope

Data Studio specs (M-02c); forecasting; reject-rule changes; any rebuild of silver or gold; any second
copy of silver; the pre-aggregated arm (open question 1); a `zone_hour_profile` twin (open question 2);
publishing the report anywhere beyond `docs/costs/benchmark.md`.

## Open questions

1. **Spec criterion 6, partial coverage:** accept the two measured arms and leave the pre-aggregated
   arm to `scale-benchmark` (M3), or extend this slice to add it? Extending means a third arm over the
   daily marts' rollups, another copy or a rebuilt table, and a second review.
2. Whether `zone_hour_profile` also deserves a twin once this number exists - it is the one mart whose
   access pattern is not filtered by date at all, so pruning may not be its lever.

A per-month table of pruning ratios instead of one month was considered and dropped: 60 months of arms
is 120 calls, and the guards and floors alone are about 13 GiB - six times this allowance.

## Review

`helm/plan-reviewer-sol` returned **REVISE** on 2026-12-04 with six findings: the 1 GiB clamp could not
bind once the guard jobs were counted; process death could strand the twin; a green run could prove
nothing; the refusal probe had no executable cap; spec criterion 6 was partly dropped; and the writes
and ledger rows were unnamed. All six are applied above - 2 GiB with a cleanup reserve, the 3-hour
dead-man switch, the typed acceptance list, `-MaxBytes` with its three-layer proof, the
partial-coverage section, and the writes and authorisations. **One revision was allowed; this is it.**
The plan goes to Daniel, not to a second round.
