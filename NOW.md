# NOW - FleetIQ

Index: NYC TLC trips in BigQuery. **M-01 PASS**; billing linked (D29); **M-02b closed; measurement PASS, `bench PASS` withheld by D37. M-02c docs closed PASS 2026-12-04; reviewer `helm/shipwright-reviewer-flash` (DeepSeek V4.1 Flash).** **M-03 portfolio case study PASS 2026-12-05; reviewer `helm/shipwright-reviewer` (GPT-6.2 Sol); committed and pushed, `d325b83`.**

## Status

**M-03 delivered.** Portfolio case study at `site/index.html`, one self-contained page fed by
`site/data/exec.json` (1,797 rows), extract at `sql/exports/exec_daily_extract.sql`; every figure
reconciles to `evals/cases.psd1`. **PASS - GPT-6.2 Sol, `helm/shipwright-reviewer`, 2026-12-05**,
scoped confirmation after two FAIL rounds. Committed and pushed to
`Daniel-Osman/FleetIQ`; head `d325b83`.

**Chart layer upgraded 2026-12-06.** `site/index.html` 104,675 -> 122,069 B: tooltips, keyboard
navigation, drag-zoom with reset, and per-chart PNG export, all in the existing vanilla JS IIFE.
Still one self-contained file - no CDN, no library, no fetch, offline from `file://`. `DATA`, the
honesty section, the footer claim and every counter are unchanged. `helm/shipwright-reviewer`
FAILed three rounds on stale `aria-live` text after zoom and pointer move; the class closed when
selection and domain state were centralised behind two setters, and `helm/shipwright-reviewer-flash`
PASSed (DeepSeek V4.1 Flash). Screenshots regenerated. Commit `21ea64b`, not pushed. BigQuery
`scripts/gate.ps1` was not run - no data or SQL touched.

**M-02b measured, `bench PASS` withheld by D37.** The arms agree and arm B read 54.7x fewer bytes;
the measurement PASS is the arms. The refusal probe's spend is unverified, so no `bench PASS` is
claimed. Report `docs/costs/benchmark.md`.

**M-02a UNPROVEN, no defect, under D33.** Four gold marts built and gated, and an independent
session's captures matched the author's, but its plan gate is `blocked` and was never cleared by
review; nothing here is signed as plan-approved.

**Canvas NOT BUILT by D38 (2026-12-05).** Dashboard 01 was authorized and never built; the three
`docs/looker/` files read `Canvas: NOT BUILT`, and the build sheet stays as the record of intent.
Counts are accepted trips, not riders. `research/FleetIQ/` is a pointer only.

Closed detail: HISTORY.md

## Next

- **M-03 closed**: `site/`, `sql/exports/` and the D38 doc edits are committed and pushed
  (`d325b83`); `sql/_rendered/` is generated and untracked.
- **Chart upgrade committed, not pushed** (`21ea64b`); pushing needs Daniel's word.
- **M-02c closed** to the two `docs/looker/` docs (PASS 2026-12-04, committed `e709064`); the
  canvas is abandoned, D38.
- **M-02a stays closed** UNPROVEN, no defect; its plan gate stays `blocked` under D33.
- **Budget live (D31):** `fleetiq-guard` on `projects/827696433055`, 5 USD/month, 50% / 100% / 100%
  forecasted; December spend 45.14 GiB of the 250 GiB default guard, no override.
- Not authorized: publish, Data Studio report, forecasting, reject-rule changes, silver rebuild.

## Verified (2026-12-05, M-03)

- playwright 1.65.2 headless at 1440x900 and 390x844: console 0 messages, 0 page errors; marks
  non-zero in all three charts; seasonality vertices 12/12/12/12/11; label overlaps 0; 390 px
  `scrollWidth 390 == innerWidth 390`, 0 offenders.
- Rendered counters equal `evals/cases.psd1`: trips 272,085,511; gross_total 4,991,498,321.60;
  1,797 rows; bounds 2017-12-31..2022-12-01; peak 9 Mar 2018 364,897; trough 12 Apr 2020 4,218.
- `sha256(sql/exports/exec_daily_extract.sql)` `82824ec4e751...` equals the run-log row for
  `fleetiq_20261205_084103_d40edf` (0 B billed, cache hit); the first run billed 10 MiB at a 16 MiB cap.

## Verified (2026-12-04, M-02b)

- Month `2019-05` chosen at run time; both arms returned 7,359 rows and fare `100,750,731.24`.
- Arm B read 176,616 B against A's 9,667,512 B (54.7x fewer, 31 partitions); both billed the 10 MiB
  per-job minimum, so the claim is bytes processed, not money.
- Twin 402,813 rows / 32,001,965 B dropped and proved absent: `scratch=0 witnesses=2`, and `bq show`
  fails; capture `docs/evidence/m02b-bench.txt`.
- Refusal probe refused at exactly 1,048,576 bytes with no `totalBytesBilled`, is charged its 1 MiB
  cap, and its spend stays unverified (D37) - that withholds `bench PASS`.
