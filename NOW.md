# NOW - FleetIQ

Index: NYC TLC trips in BigQuery. **M-01 PASS**; billing linked (D29); **M-02b closed; measurement PASS, `bench PASS` withheld by D37. M-02c docs closed PASS 2026-12-04; reviewer `helm/shipwright-reviewer-flash` (DeepSeek V4.1 Flash).** **M-03 portfolio case study PASS 2026-12-05; reviewer `helm/shipwright-reviewer` (GPT-6.2 Sol); uncommitted.**

## Status

M-03 (portfolio case study) is **PASS - GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-12-05**, scoped
confirmation of the corrections on the final tree after two FAIL rounds (9 findings, then headline
arithmetic). Delivery is `site/index.html`, one self-contained page fed by `site/data/exec.json`
(1,797 rows), with the extract query at `sql/exports/exec_daily_extract.sql`. Every figure on the
page reconciles to `evals/cases.psd1`. The page sums accepted trips, not riders. Uncommitted.

M-02c closed to docs only: `docs/looker/01-executive-command-center.md` and
`docs/looker/02-geographic-demand-intelligence.md`. PASS — `helm/shipwright-reviewer-flash`
(DeepSeek V4.1 Flash), 2026-12-04. The two docs, the plan, the ledger and this NOW line are committed as `e709064`; `sql/_rendered/bench/` stays untracked by Daniel's call. Canvas is **NOT BUILT** in all three looker docs (D38): the Data Studio build was abandoned 2026-12-05;
M-02a remains **UNPROVEN, no defect** and `bench PASS` remains withheld by D37. The research topic
was folded in on 2026-12-04 — intent at `docs/product/intent.md`, the two screen drafts at
`docs/design/`, the Makkook comparison at `docs/product/source/2026-11-24-vs-makkook.md`;
`research/FleetIQ/` is now a pointer only.

M-01 (foundation checkpoint) is **PASS - GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-11-24.**
Door: two-way - the billing link is reversible; publish is not authorized. Billing was linked after
the signoff (D29), so the sandbox no longer applies.

M-02a runs under Daniel's named bypass (D33): its plan gate is **`blocked`** and was never cleared
by review, so nothing here is signed as plan-approved. Built 2026-11-26, gated 2026-12-03. Four gold
marts: `zone_dim` 260, `exec_daily` 1,797, `zone_daily` 402,813, `zone_hour_profile` 42,173 rows;
owned storage 220,780,820 B. Round 4 closed it **UNPROVEN, no defect**: an independent session's
captures matched the author's. Absence is proved by a metadata count with two witnesses,
`scratch=0 witnesses=2`, corroborated by a failing `bq show`; a bare 0 cannot tell a dropped table
from a blind view. Captures `m02a-final-gate.txt` (229 lines, `GATE_EXIT=0`, manifest
`6d2fce7e9caad0ae`) and `m02a-independent-gate.txt` (same digest, 14/14 and 21/21).

**M-02b measured 2026-12-04.** Month `2019-05` chosen at run time (7,359 rows); twin 402,813 rows /
32,001,965 B with a three-hour expiration, dropped and proved absent in the same run. Arms returned
7,359 rows and fare `100,750,731.24` each; arm B processed 176,616 B against A's 9,667,512 B (54.7x
fewer, 31 partitions), while both billed the 10 MiB per-job minimum. Report:
`docs/costs/benchmark.md`; capture: `docs/evidence/m02b-bench.txt`. **`bench PASS` is withheld**:
the refusal probe was rejected before execution with no `totalBytesBilled`, is charged its 1 MiB
cap by ruling, and its spend stays unverified (D37). The measurement PASS is the arms; no defect
claimed. **Closed 2026-12-04**: `shipwright-reviewer` (GPT-6.2 Sol) PASS on the measurement record,
door two-way; the withheld line stands.

Spend: December month-to-date **45.14 GiB** of the 250 GiB default guard, at the last guard in
`docs/evidence/m02b-gate-2.txt`; no ceiling override is set. M-02b's benchmark snapshot was
**719 MiB of its 2,048 MiB** at its cutoff, the witness job `fleetiq_20261204_045039_0ed56c`
(507 through B4 + 212 for the final run). The ledger now holds **184 rows** from `03:11`; the two
gate runs that followed are outside the slice. The `02:12` inline row is M-02a evidence. Older rows
stand: the first gate added 700 MiB over 70 rows and its injection 201 MiB over 12, with ~164 MiB
the killed first attempt; sandbox defaults cleared 2026-11-26 (D30).

## Next

- **Committed earlier**: docs `e709064`, record `7b99a5d`, research fold `48e733b`. **M-03 is
  uncommitted**: `site/`, `sql/exports/`, the D38 doc edits and the run-log rows; `sql/_rendered/bench/`
  stays untracked by Daniel's call.
- **Canvas abandoned (D38), 2026-12-05**: dashboard 01 was authorized on 2026-12-04 and never built;
  three automation passes failed on the editor's transient menus. The three `docs/looker/` files now
  read `Canvas: NOT BUILT`; the build sheet stays as the record of what was intended.
- Build sheet review: `shipwright-reviewer-flash` REVISE twice - the `2019-05` witness credited with
  a volume check the benchmark cannot supply, then one leftover row carrying the same claim. Both
  fixed; the final row was checked by direct read, not by a third review. Other checks passed:
  counters, project id, nine fields, cap quote, spec files byte-identical to HEAD.
- **M-02a stays closed** UNPROVEN, no defect; its plan gate stays `blocked` under D33.
- **Budget live (D31):** `fleetiq-guard` on `projects/827696433055`, 5 USD/month, 50% / 100% / 100%
  forecasted. `sql/00_setup/budget.json` was never produced; the live budget is the record.
- Not authorized: commit, push, publish, Data Studio report, forecasting, reject-rule changes,
  silver rebuild.

## Verified (2026-12-05, M-03)

- playwright 1.65.2 headless at 1440x900 and 390x844: console 0 messages, 0 page errors; marks
  non-zero in all three charts; seasonality vertices 12/12/12/12/11; label overlaps 0; 390 px
  `scrollWidth 390 == innerWidth 390`, 0 offenders.
- Rendered counters equal `evals/cases.psd1`: trips 272,085,511; gross_total 4,991,498,321.60;
  1,797 rows; bounds 2017-12-31..2022-12-01; peak 9 Mar 2018 364,897; trough 12 Apr 2020 4,218.
- `sha256(sql/exports/exec_daily_extract.sql)` `82824ec4e751...` equals the run-log row for
  `fleetiq_20261205_084103_d40edf` (0 B billed, cache hit); the first run billed 10 MiB at a 16 MiB cap.

## Verified (2026-12-04)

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

## Verified (2026-11-24, M-01)

- `bronze_rows,silver_rows,reject_rows,identity_holds` = `279279726,272085511,7194215,true`.
- Seven counters sum to `7194215`; anchor eval `1282`; boundary holdout
  `21600000000,accepted` / `21600000001,reject_out_of_range_timestamp`.
- Guard self-test 17/17; ten shim refusals at `payload calls 0`; eight gate injections refuse.

## Gate record

- Plan gate **`blocked`**: REVISE x3 at the default tier, REVISE x3 at Sol then a usage limit;
  revision 4 final by Helm's steer. Not waived.
- M-02a plan gate **`blocked`**: REVISE once (DeepSeek V4.1 Flash), twice (GPT-6.2 Sol); three
  material findings fixed, two deferred in `docs/decisions.md`. Execution is D33, not approval.
- M-01 milestone: **PASS - GPT-6.2 Sol, 2026-11-24**, after three FAIL rounds.
- M-02a milestone: rounds 1-3 FAIL (fixed and re-proved); **round 4 UNPROVEN, no defect**.
- M-02b milestone: **PASS - GPT-6.2 Sol, 2026-12-04**, measurement record only, door two-way;
  `bench PASS` withheld by D37. Report review: one REVISE, three findings, all fixed.

## Evidence

- `docs/evidence/m02a-final-gate.txt` - 229 lines, `GATE_EXIT=0`, manifest `6d2fce7e9caad0ae`.
- `docs/evidence/m02a-oracle-nocache.txt` - cache-off, 0 rows, `18,344.00 MiB`.
- `docs/evidence/m02a-inject-gold-drop-zone.txt` - 42 lines, `INJECT_EXIT=1`, witness count echoed.
- `docs/evidence/m02a-independent-gate.txt` - separate session, same digest, `GATE_EXIT=0`.
- `docs/evidence/m02a-independent-inject.txt` - 42 lines, `INJECT_EXIT=1`, reconciles short by 906.
- `docs/evidence/m02b-bench.txt` - full `-Run`, all measurements green, exit 2 on withheld PASS.
- `docs/evidence/m02b-gate-1.txt` - first gate run, renamed; no exit code captured.
- `docs/evidence/m02b-gate-2.txt` - `GATE_EXIT=0`, `tests 14/14 evals 21/21 - PASS`, 53 SQL files.
- `docs/evidence/sql-manifest.txt` - `6d2fce7e9caad0aec0d79adc2e11675ff70773a78026370b405137fc6a3a3fd1`.

## Tree and cost

- Live objects: three `bronze`/`silver` views; `gold.reject_summary`, `gold.build_facts`,
  `gold.zone_dim`, `gold.exec_daily`, `gold.zone_daily`, `gold.zone_hour_profile`;
  `bench.classification` (0.20 GiB), `bench.rule_fixture`, `bench.fixture_classified`.
- Scripts `scripts/{setup,preflight,bq,build,gate,guard-attack}.ps1`; `sql/` 51 files; evals 21.
- Git: two pre-existing commits `24227f1`, `e5a5ae2`; nothing staged, committed or published.
