# NOW - FleetIQ

Index: NYC TLC trips in BigQuery. **M-01 PASS**; billing linked (D29); **M-02a CLOSED by Daniel
2026-12-04: UNPROVEN, no defect**.

## Status

M-01 (foundation checkpoint) is **PASS - GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-11-24.**
Door: two-way - the billing link is reversible; publish is not authorized. Billing was linked after
the signoff (D29), so the sandbox no longer applies.

M-02a runs under Daniel's named bypass (D33): its plan gate is **`blocked`** and was never cleared
by review, so nothing here is signed as plan-approved. Built 2026-11-26, gated 2026-12-03. Four gold
marts: `zone_dim` 260, `exec_daily` 1,797, `zone_daily` 402,813, `zone_hour_profile` 42,173 rows;
owned storage 220,780,820 B (0.21 GiB). Round 3's re-read (2026-12-04) failed the dataset-listing
proof: `ConvertFrom-Json` on a non-list body such as `{}` yields an object with no properties, so a
successful command that is not a real listing can fake absence. The proof is now a metadata count
with two witness tables: `FORMAT('scratch=%d witnesses=%d', COUNTIF(table_name='tmp_zone_daily'),
COUNTIF(table_name IN ('classification','rule_fixture')))` must read exactly `scratch=0 witnesses=2`,
`bq show` must also fail, and the pass line echoes the probe text. A bare 0 cannot tell a dropped
table from a view that cannot see `bench`. Both captures re-ran green on this tree:
`m02a-final-gate.txt`, 229 lines, `GATE_EXIT=0`, manifest `6d2fce7e9caad0ae`. A separate session,
not the author, re-ran both on the same tree: `m02a-independent-gate.txt`, 229 lines,
`GATE_EXIT=0`, 14/14 and 21/21 over 35 executions, same digest `6d2fce7e9caad0ae`;
`m02a-independent-inject.txt`, 42 lines, `INJECT_EXIT=1`. The oracle's fresh
scan is proved cache-off at 18,344 MiB with 0 rows (`docs/evidence/m02a-oracle-nocache.txt`).

Spend: December month-to-date 43.12 GiB on the default 250 GiB guard - no ceiling override is set.
Google's free tier is 1 TiB querying per billing account (D32); the guard is about four times
stricter. M-02a's three large CTAS billed `18,330.00 MiB` each; `zone_dim` billed 10 MiB after D34.
The 2026-12-04 ledger holds 347 rows totalling 3.85 GiB, and two 10 MiB metadata probes ran outside
it; from 42.08 GiB after the round-3 captures, the independent gate added 700 MiB over 70 ledger rows
and its injection 201 MiB over 12, with the remaining ~164 MiB the killed first attempt - not new
marts. The sandbox's 60-day defaults were cleared on 2026-11-26 (D30).

## Next

- **M-02a closed.** Daniel closed it 2026-12-04 as UNPROVEN, no defect: a separate session's gate and
  injection captures matched the author's, and round 4 found nothing. The reviewer cannot execute and no
  novel holdout ran, so the plan gate stays `blocked` under D33 and M-02 is not signed as PASS.
- **M-02b** needs its own plan and Daniel's go before any spend; **then M-02c**. Roadmap:
  `tasks/plan-m02.md`.
- **Budget live (D31):** `fleetiq-guard` on `projects/827696433055`, 5 USD/month, 50% / 100% / 100%
  forecasted. `sql/00_setup/budget.json` was never produced; the live budget is the record.
- Not authorized: commit, push, publish, Data Studio report, forecasting, reject-rule changes,
  silver rebuild, M-02b or M-02c.

## Verified (2026-12-04)

- Marts, `BUILD_EXIT=0` 2026-11-26: 260 / 1797 / 402813 / 42173; owned 220,780,820 B. `zone_daily`
  is DAY-partitioned on `service_date` and clustered on `zone_id`; `exec_daily` partitioned;
  `zone_dim` and `zone_hour_profile` neither.
- Six gold tests return zero rows, including the oracle, which matched both grains two-way.
  Cache-off scan: `18,344.00 MiB`, cap 25 GiB, 0 rows.
- M7 injection: `m02a-inject-gold-drop-zone.txt`, 42 lines, `INJECT_EXIT=1`, quoting
  `copy dropped: the metadata probe returned 'scratch=0 witnesses=2' and bq show exited 2`. Cleanup
  fails closed unless the count is exactly `scratch=0 witnesses=2` and `bq show` also fails.
- Four gold evals; 21 cases, 14 tests, discovery set-equal both ways.
- `docs/model/erd.md` and `docs/model/dictionary.md` match live schema both ways (5/9/8/7 fields),
  in schema order; `zone_id` STRING, `duration_sum` INTEGER microseconds, money NUMERIC.
- `scripts/preflight.ps1`: 16/16 self-test; inventory `185,528,122` B before the marts.
- Gate caps follow each test: oracle 25 GiB, all others 2 GiB (D35).

## Verified (2026-11-24, M-01)

- `bronze_rows,silver_rows,reject_rows,identity_holds` = `279279726,272085511,7194215,true`.
- Seven counters sum to `7194215`; anchor eval `1282`; boundary holdout
  `21600000000,accepted` / `21600000001,reject_out_of_range_timestamp`.
- Guard self-test 17/17; ten shim refusals at `payload calls 0`; eight gate injections refuse.

## Gate record

- Plan gate **`blocked`**: REVISE x3 at the default tier, REVISE x3 at Sol then a usage limit;
  revision 4 final by Helm's steer. Not waived.
- M-02a plan gate **`blocked`**: REVISE (DeepSeek V4.1 Flash), REVISE twice (GPT-6.2 Sol), both
  `Escalate: yes`; three material findings fixed, two deferred verbatim in `docs/decisions.md`.
  Execution is D33, a named bypass - not plan approval.
- M-01 milestone: **PASS - GPT-6.2 Sol, 2026-11-24**, after three FAIL rounds.
- M-02a milestone: **round 1 FAIL** (two Highs, fixed and re-proved); **round 2 FAIL** (one High,
  fixed and re-proved); **round 3 FAIL** (one High: the listing proof; witness fix re-ran green);
  **round 4 UNPROVEN, no defect** (independent captures match the author's; the reviewer cannot
  execute and no novel holdout ran; close decision with Daniel).

## Evidence

- `docs/evidence/m02a-final-gate.txt` - 229 lines, `GATE_EXIT=0`, manifest `6d2fce7e9caad0ae`;
  witness fix re-run on this tree.
- `docs/evidence/m02a-oracle-nocache.txt` - oracle cache-off, 0 rows, `18,344.00 MiB`.
- `docs/evidence/m02a-inject-gold-drop-zone.txt` - 42 lines, `INJECT_EXIT=1`, `scratch=0
  witnesses=2` proved by the metadata count and echoed in the capture.
- `docs/evidence/m02a-independent-gate.txt` - separate session, 229 lines, `GATE_EXIT=0`, same
  digest `6d2fce7e9caad0ae`.
- `docs/evidence/m02a-independent-inject.txt` - separate session, 42 lines, `INJECT_EXIT=1`, copy
  rows 402812, both reconciles short by 906 trips.
- `docs/evidence/sql-manifest.txt` - manifest
  `6d2fce7e9caad0aec0d79adc2e11675ff70773a78026370b405137fc6a3a3fd1`; re-frozen after the witness
  fix.

## Tree and cost

- Live objects: three `bronze`/`silver` views; `gold.reject_summary`, `gold.build_facts`,
  `gold.zone_dim`, `gold.exec_daily`, `gold.zone_daily`, `gold.zone_hour_profile`;
  `bench.classification` (0.20 GiB), `bench.rule_fixture`, `bench.fixture_classified`.
- Scripts `scripts/{setup,preflight,bq,build,gate,guard-attack}.ps1`; `sql/` 51 files; evals 21.
- Git: two pre-existing commits `24227f1`, `e5a5ae2`; nothing staged, committed or published.
