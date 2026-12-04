# M-02b partition-pruning benchmark

Measured 2026-12-04. Capture: `docs/evidence/m02b-bench.txt`. Project
`fleetiq-analytics-2026`.

## Run facts

- Month `2019-05` chosen at run time by `sql/bench/select_month.sql` (most rows in
  `gold.zone_daily`), 7,359 rows. Selection job `fleetiq_20261204_044336_4c19e2`.
- Twin: `bench.zone_daily_unpartitioned`, 402,813 rows, 32,001,965 B, created by
  `sql/bench/bench_copy.sql` with a three-hour expiration (`exp=2026-12-04T05:46:02Z`).
  It was dropped and its absence proved in the same run; the table is absent now.
- Both arms ran cache-off at a 128 MiB cap. Admission printed
  `owned=220,780,820 B projected=32,001,965 B headroom=536,870,912 B sum=789,653,697 B <= 8,589,934,592 B`.

## Arm table

| Arm | Table | Partitions | Bytes processed | Bytes billed | Slot ms | Rows | Fare sum |
|---|---|---|---|---|---|---|---|
| A (naive) | `bench.zone_daily_unpartitioned` | 0 | 9,667,512 | 10,485,760 | 34 | 7,359 | 100,750,731.24 |
| B (daily-partitioned) | `gold.zone_daily` | 31 | 176,616 | 10,485,760 | 158 | 7,359 | 100,750,731.24 |

Slot ms varied across two runs of the same two statements: arm A 45 then 34, arm B 126 then
158; the table shows the later run. Processed bytes, billed bytes, row count and fare sum
were stable.

## What the bytes show

Arm B processed 176,616 B against arm A's 9,667,512 B, 54.7x fewer, with identical rows
(7,359) and an exactly equal fare sum (100,750,731.24). Both statements filtered
`service_date` to May 2019; `gold.zone_daily` is DAY-partitioned on `service_date`, so that
month-wide filter read only the 31 day partitions of May 2019, while the twin read every row.

Both arms **billed 10,485,760 B (10 MiB)**: BigQuery's on-demand pricing has a documented
10 MiB per-job minimum (<https://cloud.google.com/bigquery/pricing#on-demand>), and this
month is small enough that both scans sit under it. The honest claim is processed bytes,
not billed cost.

## What did not improve

- **Billed cost** was equal, 10 MiB each, for the reason above.
- **Slot ms** was not lower for arm B in this run (34 vs 158); repeats moved both, so this
  run gives no slot-time claim either way.
- **Storage and build**: the twin costs 32,001,965 B of storage while it exists and a 31 MiB
  billed scan to build.
- **Pruning pays only on filtered reads.** That is an expectation here, not a measurement: both
  captured arm statements carry the `service_date` predicate, and no arm read either table
  unfiltered.

## Partial coverage of spec criterion 6

`docs/specs/SPEC-data-foundation.md:137-138` asks for naive vs partitioned+clustered vs
pre-aggregated, with bytes and elapsed, plus what did not improve. This run measures:

- naive (A) and daily-partitioned (B): measured, above;
- clustering on `zone_id`: **not tested**;
- pre-aggregated: **not measured**, owned by `scale-benchmark` (M3).

The criterion is partly covered, not met. Closing it is a scope decision, not a result of
this report.

## PASS withheld

Every measurement above is green, but the run did not print `bench PASS`. The refusal probe
(`fleetiq_20261204_044938_552c2b`) was rejected before execution with
`reason: bytesBilledLimitExceeded` and reports no `totalBytesBilled`. By Daniel's 2026-12-04
ruling such a job is charged its full 1 MiB cap and its spend stays unverified, so the run
ended:

```
spend unverified: billed bytes did not read for 1 job(s): refusal probe (fleetiq_20261204_044938_552c2b)
```

PASS is withheld by ruling, not by a defect. The refusal itself is proved: exit 1,
`maximumBytesBilled = 1048576` in the job, and the cap-refusal message.

The reviewer's 2026-12-04 PASS (GPT-6.2 Sol, door two-way) covers this measurement record only;
the withheld `bench PASS` line stands (D37).

## Spend

Benchmark run snapshot, not the current month figure:

- This slice: **719 MiB of the 2,048 MiB allowance** at its cutoff, the witness job
  `fleetiq_20261204_045039_0ed56c`, from the ledger's 44 rows since `03:11`
  (`docs/costs/run-log.csv`).
- Month-to-date at that run's last guard: **43.76 GiB** of the 250 GiB project guard (that figure
  includes the guard's own 20 MiB check).
- The gate runs that followed are **not part of the M-02b slice**; `NOW.md` carries the current
  ledger and month figures.
- No claim beyond those readings. The probe's 1 MiB is a charged cap, not a measured bill.
