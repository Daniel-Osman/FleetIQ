# NOW - FleetIQ

Index: NYC TLC trips in BigQuery. M-06 portfolio completion (Arc C) recorded bypass, committed `e91edad`, pushed; M-05 decision intelligence PASS (Arc B), committed `73b4a9a`, pushed; M-04 forecast PASS; M-02a unproven, bench withheld, canvas not built. Next: Arc B.

## Status

**M-06 portfolio completion (Arc C), 2026-12-08.** Dashboards 02-05 ship as page sections in the one self-contained `site/index.html`: geographic demand, forecast, and decision lab. Page 122,069 -> 1,127,230 B; README 4,008 -> 6,885 B; screenshots regenerated. The final reviewer verdict was FAIL solely because Arc C had no separate plan gate; Daniel accepted a recorded bypass. Every product check passed. Tree HEAD `adc587e`, 13 dirty paths before commit; committed `e91edad`, pushed.

**M-05 decision intelligence PASS 2026-12-08.** Simulated fleet allocation across zones for one (day-of-week, hour) slot by exact-rational largest remainder under volume, yield and balanced rules; 8-week backtest assumes 100 trips/vehicle/week and measures captured pickup volume only. `site/data/allocation.json` 902,643 B, sha `7036895b...4caf`, equals the captured cell of job `fleetiq_20261208_103914_2c0d8f`. Simulation only: it cannot see unserved demand; no savings or profit claim. **PASS - GPT-6.2 Sol, helm/shipwright-reviewer, 2026-12-08, independent (ran the gate itself).**

**M-04 demand forecast PASS 2026-12-07.** ARIMA_PLUS over `gold.exec_daily` against a seasonal-naive baseline on two frozen holdouts. Experiment 1 (84 days) the model loses: MAE 23,479.726183 / MASE 0.275682 vs baseline 11,958.690476 / 0.140410, relative 1.963403. Experiment 2 (28 days, training end 2022-11-03) the model wins: 15,457.273323 / 0.544104 vs 16,420.107143 / 0.577996, relative 0.941363. MAPE is a caveat, counts are accepted trips. Data delivery `site/data/forecast.json` 44,006 B, byte-identical to job `fleetiq_20261207_090032_68f18f`'s cell; chart 04 stays Arc C. **Committed `d142afc`, not pushed.**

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

- Arc C M-06 committed `e91edad`, pushed.
- **Arc B M-05 committed `73b4a9a`, pushed**; Arc C is next.
- **M-04 committed, not pushed** (`d142afc`); push needs Daniel's word.
- **M-03 closed**: `site/`, `sql/exports/` and the D38 doc edits are committed and pushed
  (`d325b83`); `sql/_rendered/` is generated and untracked.
- **Chart upgrade committed, not pushed** (`21ea64b`); pushing needs Daniel's word.
- **M-02c closed** to the two `docs/looker/` docs (PASS 2026-12-04, committed `e709064`); the
  canvas is abandoned, D38.
- **M-02a stays closed** UNPROVEN, no defect; its plan gate stays `blocked` under D33.
- **Budget live (D31):** `fleetiq-guard` on `projects/827696433055`, 5 USD/month, 50% / 100% / 100%
  forecasted; December spend 45.14 GiB of the 250 GiB default guard, no override.
- Not authorized: publish, Data Studio report, forecasting, reject-rule changes, silver rebuild.

## Verified (2026-12-08, M-05)

- Gate 3 exit 0: `tests 22/22 evals 27/27 - PASS`; manifest `cc728e2b...a47`.
- Reviewer's independent reruns `fleetiq_20261208_123750_13e955` / `fleetiq_20261208_123826_038c51` at 0 B; its 42-stop control rebuild matched baseline capture deltas.
- `allocation.json` 902,643 B sha `7036895b...4caf` equals the captured cell.
- Commit `73b4a9a` pushed; `git status --short` empty after it.

## Verified (2026-12-08, M-06)

- Gate 1 and independent Gate 2 captures: `docs/evidence/m06-gate-1.txt` and `docs/evidence/m06-gate-2.txt`; both exit 0, tests 22/22 evals 27/27 PASS.
- Reviewer holdouts passed, including 390 px, Saturday 03:00, yield, N=975, tie-break, byte-identical payloads/screenshots, and offline reload.
- `site/index.html` 1,127,230 B; README 6,885 B; screenshots 883,399 / 635,102 / 71,420 B.
- Commit `e91edad` pushed; `git status --short` empty after it.

## Verified (2026-12-07, M-04)

- Gate 7 `tests 19/19 evals 26/26 - PASS`, `GATE_EXIT=0`, manifest `5529c97f…296d`.
- Four zero-row holdout attacks: approved-row perturbation `fleetiq_20261207_082334_afe79b`, NULL side `fleetiq_20261207_082223_cbd28f`, series row count `fleetiq_20261207_082255_b67ad7`, and date shift `fleetiq_20261207_085906_2f6b6f`.
- Export cell 44,006 B sha `03c84a51…9b8c` equals `site/data/forecast.json`.
- Commit `d142afc` on `e5a1bbe`; `git status --short` empty after it; 62 paths committed.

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
