status: generated from dump/2026-11-19-fleetiq-enterprise-data-intelligence.md on 2026-11-21

# User flows — FleetIQ

**DRAFT — not approved.** These are journeys through the six screens in
`screen-inventory.md`, not interaction designs.

## F1 — Recruiter opens the report cold

1. Follows the portfolio link → report cover.
2. Cover states: source (NYC TLC yellow trips 2018–2022, 279.3M rows), what is measured versus
   modelled, and that allocation output is a simulation.
3. Clicks "Executive Command Center". Reads six charts without signing in.
4. Notices a 2020 trough → clicks the 2020 months → sees the drop in trips with fare per trip
   roughly flat.
5. Exit: one sentence they can repeat — "volume collapsed in 2020, fare per trip did not."

Failure path: the report asks for sign-in → the cover must carry the same headline numbers so
the visit is not wasted.

## F2 — Analyst asks the geographic question

1. Page 02 → map of pickup bubbles by zone.
2. Filters borough = Queens → compares JFK (zone 132) with LaGuardia (138).
3. Switches the heatmap to zone 132 → sees the 14:00–18:00 peak on weekdays.
4. Wants the number: reads the ranked table, notes the year-over-year column.
5. Exit: "JFK is the single strongest zone; its peak is the afternoon bank, not the morning."

## F3 — Management asks what to do differently (not built yet)

1. Page 03 → forecast with uncertainty band against seasonal-naive.
2. Page 04 → sets vehicles = 200, strategy = balanced → allocation across five area groups.
3. Reads the backtest column: modelled outcome versus last-week-volume baseline.
4. Exit: a recommendation stated with its assumption and its error, never as a measured profit.

## F4 — Reviewer checks the numbers

1. Opens the repo, reads `docs/costs/benchmark.md`.
2. Runs `./scripts/gate.ps1` → tests and evals pass, bytes caps printed.
3. Runs one mart query by hand and matches it to the report's KPI.
4. Exit: the report is reproducible from the public dataset.

## F5 — Cost guard

1. Anyone about to run a query opens `scripts/bq.ps1`; the cap is part of the call.
2. Over-cap query → BigQuery refuses with `bytesBilledLimitExceeded`; the runner prints the cap
   it would have needed.
3. Exit: no query runs uncapped, so the free tier survives a mistake.
