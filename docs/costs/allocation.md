# Allocation engine - M-05 cost record

Spec: `docs/specs/SPEC-allocation-engine.md` revision 2. Every wrapper call is capped; the
guard's own 100 MiB cap is charged on each call. The rows below are quoted from
`docs/costs/run-log.csv`.

## Jobs

| Job | What | Processed B | Billed B | Cap B |
|---|---|---|---|---|
| `fleetiq_20261208_091453_81f322` | extract, first submission - query error (syntax) | unreadable | unreadable | 100,663,296 |
| `fleetiq_20261208_091621_b42c4f` | extract, second submission - query error (syntax) | unreadable | unreadable | 100,663,296 |
| `fleetiq_20261208_092200_89bbfd` | extract, first green run - **zero rows** | 3,930,404 | 20,971,520 | 100,663,296 |
| `fleetiq_20261208_092957_561403` | extract re-run - cache hit, **zero rows** | 0 | 0 | 100,663,296 |
| `fleetiq_20261208_095035_e167ff` | verify diagnostic, attempt 1 - query error (`FORMAT` %d on NUMERIC) | unreadable | unreadable | 100,663,296 |
| `fleetiq_20261208_095214_294683` | verify diagnostic, attempt 2 - query error (unresolved name `base`) | unreadable | unreadable | 100,663,296 |
| `fleetiq_20261208_095415_6f3008` | verify diagnostic - 20 check rows, 2 non-zero | 2,788,106 | 20,971,520 | 100,663,296 |
| `fleetiq_20261208_101003_b161d4` | inline probe (statement text not in the log) - query error | unreadable | unreadable | 33,554,432 |
| `fleetiq_20261208_101037_95c4b6` | inline probe (statement text not in the log) | 5,275,645 | 31,457,280 | 33,554,432 |
| `fleetiq_20261208_102215_ffa456` | zone gap query - one row: zone 103, profile_rows=0, accepted_trips=0 | 5,275,645 | 31,457,280 | 33,554,432 |
| `fleetiq_20261208_102455_f1cb7a` | zone gap re-run - cache hit | 0 | 0 | 33,554,432 |
| `fleetiq_20261208_103914_2c0d8f` | extract re-run after the zone fix - **one row, one cell** | 2,796,400 | 31,457,280 | 100,663,296 |
| `fleetiq_20261208_105129_9bfa20` | apportionment test, attempt 1 - query error (`Column name w is ambiguous`) | unreadable | unreadable | 33,554,432 |
| `fleetiq_20261208_105250_91cdeb` | apportionment test - **zero rows** | 0 | 0 | 33,554,432 |
| `fleetiq_20261208_105330_3e4a00` | marts test after the D47 one-way correction - **zero rows** | 14,974,026 | 31,457,280 | 100,663,296 |
| `fleetiq_20261208_105404_ede648` | backtest test, attempt 1 - query error (`Column name d is ambiguous`) | unreadable | unreadable | 134,217,728 |
| `fleetiq_20261208_105608_f6b75d` | backtest test - **zero rows** | 478,043 | 10,485,760 | 134,217,728 |
| `fleetiq_20261208_105639_4bd3c3` | eval `gold_zone_hour_profile_rows` - scalar **42173** | 0 | 0 | 33,554,432 |
| `fleetiq_20261208_110806_1ed077` | negative extract (one reference allocation moved one vehicle) - **zero rows, no payload** | 2,796,400 | 31,457,280 | 100,663,296 |
| `fleetiq_20261208_115505_153fca` | overflow-bound fixture (`balanced` weight x 1e11) - **zero rows, no payload** | 2,796,400 | 31,457,280 | 100,663,296 |
| `fleetiq_20261208_115733_2efe13` | extract re-run after the overflow-safe bound - **one row, one cell, byte-identical payload** | 2,796,400 | 31,457,280 | 100,663,296 |

Guard rows: seven for this arc - `fleetiq_mtd_aa960a55`, `fleetiq_mtd_041d0464`, `fleetiq_mtd_25f2834f`,
`fleetiq_mtd_3cf060b8`, `fleetiq_mtd_7505939c`, `fleetiq_mtd_28ac9926`, `fleetiq_mtd_bf853fc6` - each
381,174 B processed / 20,971,520 B billed / 104,857,600 B cap. Five more since: `fleetiq_mtd_f6f26475`
and `fleetiq_mtd_147792bd` at 381,174 B processed, `fleetiq_mtd_4bc70a4d`, `fleetiq_mtd_bd16962b` and
`fleetiq_mtd_893f3225` at 386,764 B - all 20,971,520 B billed / 104,857,600 B cap. Six more for the
four calls and two reruns: `fleetiq_mtd_0436d820`, `fleetiq_mtd_f293b6ad`, `fleetiq_mtd_6043a75c`,
`fleetiq_mtd_50395788`, `fleetiq_mtd_3eb5a5ad`, `fleetiq_mtd_d30f5520` - each 386,764 B processed /
20,971,520 B billed / 104,857,600 B cap. One more for the negative extract: `fleetiq_mtd_ddafe3e1` -
386,764 B processed / 20,971,520 B billed / 104,857,600 B cap. Two more for the fix pass:
`fleetiq_mtd_bbf3e3f6` and `fleetiq_mtd_b058987c` - each 395,466 B processed / 20,971,520 B billed /
104,857,600 B cap.

The four test calls ran one at a time (2026-12-08). The marts test was corrected to D47's one-way
zone checks before it ran (a mart zone must be in `zone_dim`; the dimension may hold unobserved
zones; no row is invented). Two tests failed first on SQL bugs in the tests themselves, not the
data: the apportionment test selected `v.w` and `vw.W`, which BigQuery resolves as one name, so a
later `WHERE w = 0` was ambiguous - aliased to `w_total`; the backtest test had the same
case-insensitive collision on `d`/`D`, `r`/`R`, `w`/`W` - renamed to `d_total`, `r_total`,
`w1_d_total`, `w1_r_total`, `w_total`. Both were rerun at the same caps; no data, threshold or
frozen value changed. Every green call returned an empty result (the eval returned `42173`).

`sql_sha256` of the submitted extract body (trailing whitespace trimmed):
`ebf4ba0ce59a94e74fac8cc83da76e809862c4dc1f6d695d1d5ca9fdb9e9a0a5` - stamped on both green
extract run-log rows, equal to the hash of the file on disk (the file is unchanged by the
diagnostic pass). The diagnostic rows carry their own hashes, superseded attempts included:
`e9cda10d...` (attempt 1), `4cac6a13...` (attempt 2), `e3a65aab...` (the green run).
`payload_sha256`: none in this pass - no payload was produced. The zone fix's run below is the
first payload: `sql_sha256`
`f6570787ba5c6014b27b51e4634423fc5aea31f8403444f60c91990606b9ac24`, `payload_sha256`
`7036895bff58b5abe497b4fa6af67eb2bed2525175e1458222a6cfa5b94d4caf` (902,643 B, written to
`site/data/allocation.json` and `docs/evidence/allocation-extract-cell.json`). The fix pass below
changed the extract body again, so that body hash is superseded: the current `sql_sha256` is
`1864288f129c02f1eea15185adb0f62d9042b3bd14994fae890e91104c3de460`; the payload hash is unchanged.

## The outcome: zero rows, no payload

Both green runs returned **zero data rows** and no header: the wrapper's stdout was empty, so no
capture file exists and `site/data/allocation.json` was not written. This is the spec's "zero
data rows" outcome, not a stream loss: `bq show -j fleetiq_20261208_092957_561403` reports
`cacheHit=true`, replaying `89bbfd`'s result, and `89bbfd`'s write step records
`recordsWritten: "0"`. The extract's `verify` block found `bad != 0` and its `WHERE v.bad = 0`
emitted nothing. Which check failed is named below by the diagnostic run.

## The diagnostic: which check fired (2026-12-08)

`sql/_rendered/allocation/allocation_verify_diag.sql` is the extract's CTEs verbatim with the
verify block made row-wise: one row per check, its count and example offenders, no payload gate.
Ran at 100,663,296 B as `fleetiq_20261208_095415_6f3008` (2,788,106 processed / 20,971,520
billed), after two analysis-error attempts (`fleetiq_20261208_095035_e167ff`,
`fleetiq_20261208_095214_294683`; no readable byte count, charged their caps). Capture:
`docs/evidence/allocation-verify-diag-3.txt` for the green run; the two failed attempts left no
capture file (their errors were `Invalid type for argument 3 to FORMAT; Expected INT64; Got
NUMERIC` and `Unrecognized name: base`, and both jobs are in the run-log).

Of the 20 checks, **2 are non-zero and 18 are 0** (`ref_sum`, `ref_zero_weight`,
`ref_empty_mark`, `ref_recompute`, `zip`, `slots_len`, `slot_duplicate`, `slot_range`,
`weeks_count`, `week_days`, `week_partial`, `bt_sum`, `bt_empty_mark`, `bt_bounds`,
`bt_demand`, `bt_control`, `numeric_bound`, `zones_vs_profile`):

| Check | n_bad | What it saw |
|---|---|---|
| `zones_count` | 1 | `zones=259 expected=260` |
| `zones_vs_daily` | 1 | one zone in `zones` is absent from the 119-day `zone_daily` read |

Named cause, data not SQL: `gold.zone_hour_profile` carries **259** distinct zone ids, not the
**260** `gold.zone_dim` holds (`sql/evals/gold_zone_dim_rows.sql` expects 260) - one zone in the
dimension has no pickup anywhere in the silver series, so the inner join that builds the profile
never emits it. The daily window is a subset for the same reason. The spec's acceptance 1 ("260
zones") and verify 1 are the fixed number; the diagnostic changed no threshold, metric or frozen
value, and no payload was admitted.

## The negative proof: a moved reference allocation returns zero rows (2026-12-08)

`sql/_rendered/allocation/wrongapproved_extract.sql` is the shipping extract with exactly one change
(`git diff --no-index`: 6 insertions, 1 deletion, the `alloc` expression in `ref_alloc`): for the
`balanced` strategy it moves one vehicle from zone 132 (13 -> 12) to zone 125 (1 -> 2). Both stay
non-negative, the receiver already carries weight in the peak slot, and the strategy sum stays 200.
Nothing else differs. It was run once through `scripts/bq.ps1` at cap 100,663,296 B:

```
job     fleetiq_20261208_110806_1ed077
        processed 2,796,400 B   billed 31,457,280 B (30 MiB)   elapsed 82,422 ms   cap 100,663,296 B
guard   fleetiq_mtd_ddafe3e1   processed 386,764 B   billed 20,971,520 B   cap 104,857,600 B
output  zero rows, no payload
```

The capture `docs/evidence/allocation-extract-negative.txt` is 432 B: the wrapper's lines only - no
CSV header, no `payload` field. The move leaves the sum at 200 and gives no zero-weight zone a
vehicle, so the refusal is `ref_recompute`, which compares each `alloc` to the rule recomputed from
`base`/`rem`/`base_total`/`n` and counts the two moved zones. `sql_sha256` of the negative body
(trailing whitespace trimmed):
`fe7c3992a1cbc82fdb4fc74d0bf9c5b83d369e49b8c4199290c953507411f029`. `payload_sha256`: none - no
payload was produced. The copy is deleted after the run (spec, testing).

## The overflow-safe bound (2026-12-08, fix pass)

The M-05 reviewer's finding: the guard evaluated `w_total * max_n` in `NUMERIC` to check it against
the bound (`sql/exports/allocation_extract.sql:180,374,411,567` before the fix). `NUMERIC` holds 29
integer digits, so with `w_total = 10^25` and `max_n = 10,000` the product is `10^29` and the query
errors instead of rejecting the unit and emitting no payload. The bound check must never overflow
the type it is checking.

All four sites (the three gates - reference, backtest, baseline - and the `numeric_bound` verify
count) now compare by division, never a product, with `M = 10^29 - 1`:

```
w_total <= DIV(99999999999999999999999999999, max_n)     -- M = 10^29 - 1
max_n = 0 is explicit: the bound is vacuous and the unit passes
```

Proof, for integers `w >= 0, n >= 1`: `w <= DIV(M, n)` iff `w <= floor(M/n)` iff `w * n <= M`. So it
is exactly the old predicate on an integer product (`w * n < 1e29` iff `w * n <= M`), and neither
side can overflow: no product is formed, and `DIV(M, n) <= M` is representable in `NUMERIC`.
`n = max_n` is a stop, a small positive integer (<= 10,000), so the divisor is exact. `w_total` can
carry up to 9 fractional digits; the division form is then at most stricter (`w <= floor(M/n)`
implies `w * n <= M`), never looser.

The boundary fixture `sql/_rendered/allocation/overflow_bound.sql` is the shipping extract with
exactly one line changed (`git diff --no-index`: 1 insertion, 1 deletion): the `balanced` weight is
multiplied by `100000000000` (1e11), so at the peak slot its `w_total` is `1e11 * 2 * D * R` with
`D = 2,744,403` trips and `R` the slot's fare sum (`35,271,202.46` in the payload's FLOAT64 display;
the SQL sums the exact `NUMERIC`), about `1.94e25`. The old check would compute about `1.94e29` -
past `NUMERIC`'s maximum - and error (by arithmetic; the old form was not run, a call costs its
cap). The new one refuses: `1.94e25 > DIV(M, 10000) = 9999999999999999999999999 = 10^25 - 1`. The
fixture ran as `fleetiq_20261208_115505_153fca` at cap 100,663,296 B: 2,796,400 processed /
31,457,280 billed / 97,947 ms, **zero rows, no query error** (capture
`docs/evidence/allocation-extract-overflow-bound.txt`, 433 B).

The shipping extract re-ran after the fix as `fleetiq_20261208_115733_2efe13` at cap 100,663,296 B:
2,796,400 processed / 31,457,280 billed / 79,359 ms, one row, one field, 902,643 B,
`payload_sha256` `7036895bff58b5abe497b4fa6af67eb2bed2525175e1458222a6cfa5b94d4caf` -
byte-identical to the admitted payload, so the bound is not tripped by real data. `sql_sha256`
`1864288f129c02f1eea15185adb0f62d9042b3bd14994fae890e91104c3de460`: the body changed, the payload
did not. `site/data/allocation.json` and `docs/evidence/allocation-extract-cell.json` were
re-captured from this run (CSV parsed, one row one field, JSON valid, under 2,097,152 B).

## Envelope against D45's 2 GiB

From `docs/costs/run-log.csv`, the 42 allocation rows (2026-12-08), guard rows included:

```
readable billed       713,031,680 B   (21 guard rows x 20,971,520 = 440,401,920;
                                       seven payloads at 31,457,280, one at 10,485,760,
                                       two at 20,971,520; four cache/no-scan runs at 0)
unreadable bills      7 rows, charged their caps:
                      4 x 100,663,296 + 33,554,432 + 134,217,728 + 33,554,432 = 603,979,776 B
ceiling               1,317,011,456 B
D45 ceiling           2,147,483,648 B
headroom              830,472,192 B
pre-submission check  1,212,153,856 + 2 x (104,857,600 + 100,663,296) = 1,623,195,648 B <= 2,147,483,648 B
```

Arithmetic: 713,031,680 + 603,979,776 = 1,317,011,456; 2,147,483,648 - 1,317,011,456 = 830,472,192.
The pre-submission check quoted is the one made before this pass's two calls: the then-ceiling
1,212,153,856 B plus two guards (2 x 104,857,600) and two caps (2 x 100,663,296) = 1,623,195,648 B,
524,288,000 B under D45. The two calls billed 104,857,600 B together (two 30 MiB payloads, two
20 MiB guards), so the ceiling is 1,317,011,456 B and a further extract-shaped call would pre-check
at 1,317,011,456 + 205,520,896 = 1,522,532,352 B <= 2,147,483,648 B. Before the negative extract the
same line was 1,159,725,056 + (104,857,600 + 100,663,296) = 1,365,245,952 B, 782,237,696 B under
D45; that call and its guard billed 52,428,800 B.
Before the four test calls the same ceiling line was 824,180,736 B, so the pre-check was
824,180,736 + (33,554,432 + 100,663,296 + 134,217,728 + 33,554,432 + 4 x 104,857,600) =
824,180,736 + 721,420,288 = 1,545,601,024 B <= 2,147,483,648 B (601,882,624 B headroom at the
worst case). The seven unreadable-bill rows (two syntax-failed extract jobs, two analysis-failed
diagnostic jobs, one failed inline probe, and the two test attempts that failed on ambiguous
column names) carry no readable bill (D37: unreadable is not zero), so the ceiling line charges
them their caps, the same convention as the first pass.

The D46 gate run (2026-12-08, capture `docs/evidence/m05-gate-1.txt`) is a separate exposure, not
part of D45's envelope: its 98 wrapper rows billed 21,722,300,416 B (20.23 GiB), 19,235,078,144 B of
it the gold oracle, which did not cache-hit this time. D46 authorized it separately.

## The centroid extract (M-06 / Arc C, 2026-12-08)

| Job | What | Processed B | Billed B | Cap B |
|---|---|---|---|---|
| `fleetiq_20261208_132454_360638` | section 02 centroid extract, `sql/exports/zone_centroids.sql` - 260 rows; guard `fleetiq_mtd_354f8e2d` 474,360 / 20,971,520 / 104,857,600 | 12,454 | 10,485,760 | 33,554,432 |

## Limitations

As the spec's list: completed pickups only, no unserved demand, supply, cost or profit; the
profile is the 2017-2022 average shape; sparse cells are unobserved; the backtest assumes 100
trips per vehicle per week and `served_fare` is imputed. No figure in this file measures the
business.
