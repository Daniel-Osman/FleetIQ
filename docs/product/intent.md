status: generated from docs/product/source/2026-11-19-fleetiq-enterprise-data-intelligence.md on 2026-11-21

# FleetIQ — intent card

## What it is

A BigQuery data platform over 100M+ real NYC TLC taxi trips, in bronze / silver / gold layers,
that ends in two things a hiring manager can open: a Data Studio report (five dashboards) and a
written case study where each chart answers a stated business decision. One of the five
dashboards, the decision simulator, models fleet allocation under stated assumptions instead of
reporting history.

## Why it exists

A portfolio piece for data-heavy employers. The source material's own framing: show "large-scale data
engineering, analytics, visualization, and measurable business decisions" (source material §3, §6) — not
another sales dashboard. It has to prove documented fact/dimension modeling, SQL beyond SELECT,
automated data-quality tests with reject counts, a 100M+ row workload, before/after query cost
numbers, and a recommendation tied to measurable KPIs.

## Who uses it

- **Reader (recruiter, hiring manager):** opens the Data Studio report and the case study; has
  no cloud account and must not need one.
- **Operator persona inside the story:** a mobility company's analyst. Management asks the six
  questions in source material §1; the dashboards answer them per decision-maker.
- **Daniel:** builds it, and drives the Data Studio canvas by hand because there is no
  report-authoring API.

## What success looks like

1. Gold marts exist for all five dashboards, each chart in a chart-by-chart build spec (field,
   aggregation, filter, chart type, decision it answers).
2. Every silver reject rule has a measured count, and every count is asserted by a SQL test that
   fails when the rule stops holding.
3. One honest cost measurement: same question, naive public table versus partitioned + clustered
   copy, with bytes scanned and elapsed time both recorded.
4. The free tier is not exceeded: budget alert live, `--maximum_bytes_billed` on every query,
   storage under 10 GiB.
5. The report is readable without the repo, and the case study never presents a modelled gain as
   a measured saving (source material §5, §8).

## Non-goals

- No custom web dashboard and no report-authoring API — the canvas is Daniel's (decision,
  2026-11-21).
- No GCS ingestion or Python pipeline in v1: the public BigQuery tables are read in place.
- No real-time / streaming.
- No taxi-demand truth claims: completed trips are not total demand, and allocation output is a
  simulation (source material §5).

## The one constraint that matters

Cost safety over ambition. Everything must fit the BigQuery free tier and a $5 budget, so the
storage budget (10 GiB) picks the data range, not the other way round.

## Open questions

- Which years? Storage cap rules out copying 2018–2022 (32.3 GiB). Open: gold-only over the full
  public range, which costs query bytes but no storage.
- Does the briefing include green/FHV trips, or yellow only? Slices so far: yellow only.
- Which Data Studio edition does the free connector land on now that Data Studio and Data Studio
  Pro both exist? `checked https://docs.cloud.google.com/data-studio/welcome 2026-11-21` — the
  page names two editions but not the connector parity.
