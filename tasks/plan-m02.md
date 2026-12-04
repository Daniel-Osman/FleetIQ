# Roadmap - M-02: gold marts, benchmark, Data Studio specs

**NOT APPROVED. No slice started.** This file is a roadmap, not a plan: only M-02a has a written,
reviewable plan (`tasks/plan-m02a.md`). M-02b and M-02c get their own plan and their own review when
the slice before them lands.

Spec: `docs/specs/SPEC-data-foundation.md`, plus the two provisional dashboard specs. M-01 is PASS
(GPT-6.2 Sol, 2026-11-24) at 273.19 GiB month-to-date; the 250 GiB default refuses every job until
December, so nothing here can run yet. Billing is linked (D29): Data Studio can connect, but no report exists and no slice has started.

## Why the split

M-02 as one plan mixed three different risks and three different gates: SQL that writes storage,
a benchmark that must prove a claim about pruning, and documents that describe a canvas that needs a linked billing project and a report nobody has
built. Reviewing that as one slice forced one verdict over a
storage decision, a measurement and prose. Split by the thing being proved:

| Slice | Proves | Writes | Blocks |
|---|---|---|---|
| M-02a | the marts reconcile at their own grain | gold tables + model docs | nothing |
| M-02b | the pruning claim is real, measured, and its cost is on record | one copy table, `docs/costs/benchmark.md` | M-02a's marts |
| M-02c | each chart answers one stated decision | docs only | M-02a's marts; canvas unblocked by billing (D29), not started |

Dependencies run one way: **M-02a → (M-02b, M-02c)**. M-02b and M-02c are independent of each other.
A PASS on one slice is not a PASS on M-02 as a whole; `data-foundation` stays `next` until all three
land or Daniel closes the remainder.

## M-02a - gold marts, dimension, model docs

Plan: `tasks/plan-m02a.md`. Scope: `gold.exec_daily`, `gold.zone_daily`,
`gold.zone_hour_profile`, `gold.zone_dim`; grain tests and reconciliation; `docs/model/erd.md`,
`docs/model/dictionary.md`.

Gate: `./scripts/gate.ps1 -Phase gold` plus the gold evals, with the storage preflight refusing
before the first CTAS if the estimate cannot fit the 8 GiB owned bound; the 10 GiB sandbox limit is
retired by D29, but overage above the free tier is billable.

Explicitly out: benchmark, Data Studio canvas, forecasting.

## M-02b - benchmark and cost report

Starts only after M-02a PASS. One population, one predicate in every arm, cache off, job ids pasted.
Arm A reads the unpartitioned mart; arm B reads a partitioned copy on `service_date`. Both arms must
agree on count and `SUM(fare_amount)`; `bq show -j` must show the scan touched the March partition
set. Refusal proof is itself a job: a 1 MiB cap on a real scan, refused, with its job id quoted.

Output: `scripts/bench.ps1`, `sql/00_setup/bench_copy.sql`, `docs/costs/benchmark.md`, plus a
paragraph on what did **not** improve. Storage is the binding constraint: the copy is ~5.9 GiB
against a 10 GiB free-tier allowance that already holds `bench.classification` at 0.20 GiB, so the copy must be
dropped in the same run and its removal proved. Overage above the free tier is billable after D29.

## M-02c - Data Studio specs, chart by chart

Docs only: `docs/looker/01-executive-command-center.md`,
`docs/looker/02-geographic-demand-intelligence.md`. Each chart states field, aggregation, filter,
chart type and the decision it answers; ratios are `SUM(a)/SUM(b)`; the product name carries
`checked <url> <date>`. The canvas stays `UNVERIFIED`: the billing link now exists (D29), but no report has been built. The docs half of M-02c stays available and can land after M-02a whenever Daniel wants it.

## Cross-slice rules

- Every SQL file goes through `scripts/bq.ps1`: cap, path+hash provenance, one ledger row.
- The final gate hashes the four scripts and the whole SQL tree at start and end; a slice that edits
  them re-freezes those digests, and the gate prints both snapshots.
- Frozen values change only with a recorded reason in `docs/decisions.md`, never to reach green.
- Storage is preflighted and the estimate written down before any table is created; when the read is
  unavailable, the answer is a refusal, not a guess.

## Open at deferral

- Whether 2021 is the right benchmark year once gold exists - 2018 is larger and more dramatic but
  costs more storage.
- Polygon drawing versus centroid bubbles on the canvas; M-02c specifies both.
- Account-wide free-tier headroom is not observable here; the project ceiling is the only guard this
  deck can prove.
