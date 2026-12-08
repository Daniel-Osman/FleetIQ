# Timeline - FleetIQ

One line per milestone, newest first. Typed by `helm/scribe` from the verdict; the record is `tasks/todo.md`, the detail `HISTORY.md`.

## 2026-12-08 — M-06 portfolio completion (Arc C) — FAIL (recorded bypass)
Dashboards 02-05 ship as sections in the self-contained `site/index.html`: geographic demand, forecast and decision lab; page 1,127,230 B, README 6,885 B, screenshots regenerated. Not committed at HEAD `adc587e` (13 dirty paths). The reviewer failed solely for the missing separate Arc C plan gate; Daniel accepted the bypass 2026-12-08. Gates: Gate 1 `docs/evidence/m06-gate-1.txt` (Helm-run) and the independent Gate 2 `docs/evidence/m06-gate-2.txt` (reviewer-run in a disposable copy, byte-identical capture) - both exit 0, `tests 22/22 evals 27/27 - PASS`, provenance 49 executions, stack unchanged, manifest `792977d18b64d0b972841735da3cb8e195e1f6718e4b005288e104bc5fca36d1` (8,808 B, 94 entries).

## 2026-12-08 - M-05 decision intelligence (allocation engine) - PASS
Three strategies (`volume`, `yield`, `balanced`) apportion N vehicles over one (day-of-week, hour) slot by exact-rational largest remainder; sum-to-N is proved. The 8-week backtest allocates from W-1; volume is the exact-zero baseline control. 100 trips/vehicle/week is an assumption. Captured pickup volume only - no unserved demand, no savings or profit claim. `site/data/allocation.json` 902,643 B sha `7036895b...4caf`, byte-identical to extract job `fleetiq_20261208_103914_2c0d8f`'s cell.
Review history: plan gate REVISE with 7 findings, one revision; diff review FAIL on a NUMERIC guard that could overflow while checking its own bound; fix used the division-form bound `w_total <= DIV(10^29-1, max_n)` and added a 10^25 fixture; follow-up UNPROVEN until the reviewer re-ran the overflow fixture and extract (jobs `fleetiq_20261208_123750_13e955` and `fleetiq_20261208_123826_038c51`, both cache hits at 0 B, payload byte-identical) and ran the full gate itself.
Gates: gate 3 is the signing run, executed by the reviewer itself - `./scripts/gate.ps1` on the final tree -> `docs/evidence/m05-gate-3.txt`, exit 0, `tests 22/22 evals 27/27 - PASS`, `discovery OK - 22 tests set-equal both ways, 27 evals`, `provenance OK - 49 executions, each proved by path, body hash, marker, clock and cap`, `stack OK - 6 script(s) and 87 SQL file(s) unchanged from start to end`, manifest `cc728e2bea5f61da68fdc1cb38e9232e774fe8609748666a960d64f32aba7a47` (8,808 B). Gate 2 (`docs/evidence/m05-gate-2.txt`, same manifest) was the prior full run by Helm on the same tree.
Holdout: the reviewer's independent cases, each passed: the overflow fixture at 10^25 weight refused cleanly with zero rows and no query error (its own rerun `fleetiq_20261208_123750_13e955`, 0 B); the shipping extract re-executed by the reviewer returned one row and one cell, 902,643 B, sha256 `7036895b...4caf`, byte-identical to `site/data/allocation.json` (its rerun `fleetiq_20261208_123826_038c51`, 0 B); all 42 volume stops matched their baseline capture deltas in the reviewer's Node rebuild; and the three SQL tests returned zero rows (apportionment `fleetiq_20261208_105250_91cdeb`, marts `fleetiq_20261208_105330_3e4a00` 31,457,280 billed, backtest `fleetiq_20261208_105608_f6b75d` 10,485,760 billed), the eval returned 42173 (`fleetiq_20261208_105639_4bd3c3`), and the negative extract returned zero rows (`fleetiq_20261208_110806_1ed077`, 31,457,280 billed).
Tree: HEAD `475b00e`, ~26 changed or untracked paths, nothing committed.
Committed `73b4a9a` and pushed. D45 raised Arc B's ceiling to 2 GiB rerun headroom; D46 authorized the full gate; D47 records zone 103 (`Governor's Island/Ellis Island/Liberty Island`) with zero accepted trips, so the profile omits it by design and the checks are one-way while the page dictionary stays 260 entries with zeros. Arc B spend: ceiling 1,317,011,456 B · D45 ceiling 2,147,483,648 B · headroom 830,472,192 B (gate runs are outside this envelope and stated separately). Month-to-date: `102.39 GiB` of the 250 GiB ceiling, as last observed by the wrapper after gate 2; gate 3's guard rows are not included in that figure. Withholdings: spend unverified against a billing export; `bench PASS` withheld by D37; M-02a UNPROVEN; Data Studio canvas unbuilt by D38; Arc C unbuilt (`site/index.html` untouched by this milestone); M-04 commits still unpushed.

## 2026-12-07 — M-04 predictive demand intelligence — PASS
BigQuery `ARIMA_PLUS` forecast over `gold.exec_daily` versus a seasonal-naive baseline on two frozen holdouts; headline results are mixed, with the model losing experiment 1 and winning experiment 2. Committed `d142afc`; not pushed. Gates: gate 7 is the signing run - `./scripts/gate.ps1` (no flags, one script, on the final tree) -> `docs/evidence/m04-gate-7.txt`, 291 lines, 21,969 B, `GATE_EXIT=0`, manifest `5529c97f8b548f7c0af888baa34a3ebabfd7795c56ca2ce3b443069e7625296d` (8,808 B).
Holdout: the reviewer's independent holdout attacks, each run against the export at cap 67,108,864 and each defeated by the gate it targets, returning **zero rows** with no `payload` header: approved-row value perturbation `fleetiq_20261207_082334_afe79b` (one eval forecast +1,000 trips - the recomputed metric differs and `verify` counts it); NULL side `fleetiq_20261207_082223_cbd28f` (frozen `mae_model` NULL - the NULL-rejecting predicate counts it); series row count `fleetiq_20261207_082255_b67ad7` (all 14 live rows gated away - the per-series 14 gate stops it); and date shift into the training window `fleetiq_20261207_085906_2f6b6f` (one eval row moved 2022-09-09 -> 2022-09-08). The date shift **did not** fail before this fix: the row count stayed 84, every metric stayed unchanged, and the export emitted a payload; after the fix it returns zero rows, and so does the forward shift `fleetiq_20261207_085947_29f2d9` (2022-09-09 -> 2022-09-10, proving the EXCEPT in both directions - one date missing and one extra).
Tree: HEAD `e5a1bbe9331f2cd8f4d6088a39a9f2ae8a65739f`, 61 changed or untracked paths at the fifth-review pass (the 40-path tree plus the `docs/evidence/` captures and the files this pass rewrote).
Six review rounds ran on the provenance path, the first five FAIL — A2/A4 predicates that did not bind the model, old score job ids stamped on recomputed numbers, a fail-open NULL comparison, a missing per-series row-count gate, unverified dates — each closed by a named zero-row negative run. Delivery: `site/data/forecast.json` 44,006 B, byte-identical to job `fleetiq_20261207_090032_68f18f`'s cell sha `03c84a51…9b8c`. Arc spend `3,070,230,528 B` of `4,039,114,752 B`, `968,884,224 B` remaining, gate runs outside that envelope. Month-to-date `80.51 GiB` of 250. Chart 04 stays in Arc C; `site/index.html` untouched.

## 2026-12-06 - M-04 demand forecast - gates green, review pending
Schema, extraction, model holdout and forecast export built; `./scripts/gate.ps1` green on the final tree. No commit; review has not run.

## 2026-12-06 - M-03 chart layer - PASS
Tooltips, keyboard navigation, drag-zoom and per-chart PNG export in the one self-contained `site/index.html`. PASS, `helm/shipwright-reviewer-flash`. Committed, not pushed; no data or SQL touched.

## 2026-12-05 - M-03 portfolio case study - PASS
One self-contained `site/index.html` fed by `site/data/exec.json`; every figure reconciles to `evals/cases.psd1`. PASS, GPT-6.2 Sol, `helm/shipwright-reviewer`. Committed and pushed.

## 2026-12-05 - Data Studio canvas - NOT BUILT (D38)
Dashboard 01 abandoned; the three `docs/looker/` files read `Canvas: NOT BUILT`.

## 2026-12-04 - M-02c Looker specs - PASS
Two `docs/looker/` specs. PASS, `helm/shipwright-reviewer-flash` (DeepSeek V4.1 Flash). Committed.

## 2026-12-04 - M-02b benchmark - measurement PASS, bench PASS withheld
Arms compared on month 2019-05; arm B read far fewer bytes, measurement PASS. `bench PASS` withheld by D37 (refusal-probe spend unverified).

## 2026-12-04 - M-02a gold marts - closed UNPROVEN, no defect
Daniel closed M-02a on the round-4 verdict; independent captures matched. Plan gate stays `blocked` under D33.

## 2026-11-26 - billing and budget - linked
FleetIQ linked to billing by the D29 slot swap; `fleetiq-guard` budget set at 5 USD/month.

## 2026-11-24 - M-01 foundation - PASS
Bronze and silver foundation, spend guard and provenance. PASS, GPT-6.2 Sol, `helm/shipwright-reviewer`. Nothing committed.

## 2026-11-21 - promoted from research
Research topic converted: brief, SPEC-map, specs and screens.
