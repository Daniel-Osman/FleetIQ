# Timeline - FleetIQ

One line per milestone, newest first. Typed by `helm/scribe` from the verdict; the record is `tasks/todo.md`, the detail `HISTORY.md`.

## 2026-12-07 — M-04 predictive demand intelligence — PASS
BigQuery `ARIMA_PLUS` forecast over `gold.exec_daily` versus a seasonal-naive baseline on two frozen holdouts; headline results are mixed, with the model losing experiment 1 and winning experiment 2. Nothing committed, pushed, published or deployed; commit remains Daniel’s open call. Gates: gate 7 is the signing run - `./scripts/gate.ps1` (no flags, one script, on the final tree) -> `docs/evidence/m04-gate-7.txt`, 291 lines, 21,969 B, `GATE_EXIT=0`, manifest `5529c97f8b548f7c0af888baa34a3ebabfd7795c56ca2ce3b443069e7625296d` (8,808 B).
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
