# Runbook — commands and readbacks

The S1-S5 commands below were run on 2026-11-24, in this order, and their output is quoted verbatim; the addendum is 2026-11-26.
The readbacks are metadata; the two BigQuery jobs bill real bytes: S4b bills `20.00 MiB` and S4d
`177.00 MiB`.

## Addendum, 2026-11-26 - billing link

This section is current; the S2/S3 readbacks below are historical and unchanged.

- `careful-form-434619-a3` was unlinked from billing account `012264-93D14B-CC1204`; the project
  still exists and nothing was deleted.
- `fleetiq-analytics-2026` was linked to the same account. `gcloud billing projects describe
  fleetiq-analytics-2026` returns `billingEnabled: true` and `billingAccountName:
  billingAccounts/012264-93D14B-CC1204`.
- The account is back at five linked projects: `daniel-main-project`, `n8n-projects-443701`,
  `make-com-433122`, `fleetiq-analytics-2026`, `meal-planner-x5ppv7`.
- `bq ls --project_id=fleetiq-analytics-2026` still returns `bench`, `bronze`, `gold`, `silver`.
- S2's `billingEnabled: true` acceptance is now met. The sandbox's DML refusal no longer applies;
  use above the free tier can bill.
- D30 cleared the remaining 60-day defaults: all four datasets now report no default table or
  partition expiration, and all eight live objects report `expiration=none`.
- Month-to-date is `273.19 GiB`; the 250 GiB project guard still refuses every job until December.
- S3's project-scoped budget was retried and **succeeded** on 2026-11-26 (D31). `fleetiq-guard` reads
  back as 5 USD, `MONTH`, filter `projects/827696433055`, thresholds 0.5 and 1.0 current-spend plus
  1.0 forecasted. The account-scoped `fleetiq-guard-account` is unchanged.
- The create needs `CLOUDSDK_BILLING_QUOTA_PROJECT=fleetiq-analytics-2026`. gcloud's default quota
  project `daniel-helm-gws` has the Cloud Billing Budget API disabled and fails with `SERVICE_DISABLED`;
  FleetIQ has it enabled. `sql/00_setup/budget.json` was never produced - `setup.ps1` creates the
  budget from flags.
- Data Studio can now connect; no report exists.

## S2 — project and billing link

> Historical readback, 2026-11-21. See the addendum above.

`gcloud projects describe fleetiq-analytics-2026`

```
createTime: '2026-11-21T02:01:38.270Z'
lifecycleState: ACTIVE
name: FleetIQ Analytics
projectId: fleetiq-analytics-2026
projectNumber: '827696433055'
```

`gcloud billing projects describe fleetiq-analytics-2026`

```
billingAccountName: ''
billingEnabled: false
name: projects/fleetiq-analytics-2026/billingInfo
projectId: fleetiq-analytics-2026
```

**Readback:** the project is **ACTIVE** and **unlinked** — `billingEnabled: false`, no billing
account attached. This is deliberate, not an oversight: the account `012264-93D14B-CC1204` is at its
5-project quota (`Cloud billing quota exceeded`), and Daniel has not decided the question. Everything
M-01 did ran in the **BigQuery sandbox**: free tier, no billing link, nothing billable. DDL and
SELECT work; DML is refused (`DML queries are not allowed in the free tier`).

## S2b — APIs enabled

`gcloud services list --enabled --project fleetiq-analytics-2026`, filtered:

```
NAME                                 TITLE
bigquery.googleapis.com              BigQuery API
bigqueryconnection.googleapis.com    BigQuery Connection API
bigquerydatapolicy.googleapis.com    BigQuery Data Policy API
bigquerydatatransfer.googleapis.com  BigQuery Data Transfer API
bigquerymigration.googleapis.com     BigQuery Migration API
bigqueryreservation.googleapis.com   BigQuery Reservation API
bigquerystorage.googleapis.com       BigQuery Storage API
billingbudgets.googleapis.com        Cloud Billing Budget API
```

**Readback:** `bigquery.googleapis.com` and `billingbudgets.googleapis.com` are both enabled on the
FleetIQ project. The other BigQuery services were enabled with the API and are not used.

## S2c — account-wide usage is not observable

`gcloud billing accounts describe 012264-93D14B-CC1204`

```
currencyCode: USD
displayName: My Main Billing Account
masterBillingAccount: ''
name: billingAccounts/012264-93D14B-CC1204
open: true
parent: ''
```

The command shows the account's identity, name, currency and whether it is open. It shows **no
usage figure of any kind** — no bytes read, no spend, no quota consumption. BigQuery usage is
aggregated per project, and account-wide byte totals exist only in a billing export (a BigQuery
dataset fed by Cloud Billing) or in the console's reports. Neither is set up. So the account-wide
headroom cannot be measured from the CLI, and the 250 GiB project guard is the only control — it
states that blind spot on every job line.

## S3 — budget

`gcloud billing budgets list --billing-account 012264-93D14B-CC1204` failed first, because gcloud
aimed the call at its default quota project, where the API is off:

```
ERROR: (gcloud.billing.budgets.list) [danielosman960@gmail.com] does not have permission to access billingAccounts instance [012264-93D14B-CC1204] (or it may not exist): Cloud Billing Budget API has not been used in project daniel-helm-gws before or it is disabled. ... reason: SERVICE_DISABLED
```

Re-run with the quota project pointed at the FleetIQ project
(`CLOUDSDK_BILLING_QUOTA_PROJECT=fleetiq-analytics-2026`), the guard budget reads back:

```
amount:
  specifiedAmount:
    currencyCode: USD
    units: '5'
budgetFilter:
  calendarPeriod: MONTH
  creditTypesTreatment: INCLUDE_ALL_CREDITS
displayName: fleetiq-guard-account
name: billingAccounts/012264-93D14B-CC1204/budgets/b8053b5f-c768-48d3-96c1-cec1a07c480f
thresholdRules:
- spendBasis: CURRENT_SPEND
  thresholdPercent: 0.5
- spendBasis: CURRENT_SPEND
  thresholdPercent: 1.0
```

**Readback:** `fleetiq-guard-account` exists — 5 USD/month, thresholds 0.5 and 1.0, and **no
`projects` filter**, so it is account-scoped, not project-scoped.

A project-scoped budget was attempted once, exactly as the plan intended:

```
gcloud billing budgets create --billing-account=012264-93D14B-CC1204 --display-name=fleetiq-guard \
  --budget-amount=5USD --filter-projects=projects/fleetiq-analytics-2026 \
  --threshold-rule=percent=0.5 --threshold-rule=percent=1.0 --calendar-period=month

ERROR: (gcloud.billing.budgets.create) INVALID_ARGUMENT: Request contains an invalid argument.
```

**Readback:** refused with `INVALID_ARGUMENT`. A project-scoped budget cannot be created for a
project with no billing link — the filter names a project the billing account does not know. Not
retried. The backlog line `sql/00_setup/budget.json` is therefore still absent, and the guard that
exists is the account-level one above.

## S4 — the wrapper: cap, job id, log row, project guard

`./scripts/bq.ps1 q "SELECT 1 AS ok"`

```
ok
1
job fleetiq_20261124_053532_7b3315 ok  billed 0.00 MiB  elapsed 6461 ms  cap 1 GiB
  guard: project-scoped; account-wide usage not observable without billing export.
```

Its row in `docs/costs/run-log.csv`:

```
2026-11-24T05:35:44.3040075+02:00,inline,fleetiq_20261124_053532_7b3315,0,0,6461,1073741824
```

**Readback:** exit 0, `bytes_processed` 0, `bytes_billed` 0, cap recorded as `1073741824`.

**Historical — superseded 2026-11-24 by D17. Not evidence for the current guard.** The guard no
longer reads the CSV, so a forged CSV row cannot prove or disprove anything. Kept because it was
run and recorded, not because it still holds. On 2026-11-21 the real log was copied to
`%TEMP%\fleetiq_runlog_real.csv`, one row was appended claiming `267000000000` billed bytes for
this month, and the same `SELECT 1` was re-run:

```text
> reconstructed from memory, not verbatim.
> The command exited 2 with a project-ceiling refusal and no target job submitted.
> The exact bytes are not recoverable, and the 250 GiB figure once written here is wrong for
> 2026-11-21: the ceiling was 150 GiB until D11 raised it to 250 GiB on 2026-11-24.
FORGED_EXIT=2
```

That proved the CSV-derived guard of the time. The current guard is proved by the three blocks
below.

### S4b — the guard refuses at the submission boundary (2026-11-24)

`./scripts/bq.ps1 guard` runs the decision table with no BigQuery call:

```
guard-selftest metadata empty -> REFUSE OK
guard-selftest metadata garbage -> REFUSE OK
guard-selftest metadata bare number, no JSON -> REFUSE OK
guard-selftest metadata zero rows -> REFUSE OK
guard-selftest metadata two rows -> REFUSE OK
guard-selftest metadata truncated JSON -> REFUSE OK
guard-selftest metadata non-numeric used -> REFUSE OK
guard-selftest metadata negative used -> REFUSE OK
guard-selftest metadata zero -> allow OK
guard-selftest metadata 256 GiB parses -> allow OK
guard-selftest decision 0 GiB used -> allow OK
guard-selftest decision exactly at ceiling -> allow OK
guard-selftest decision one byte over -> REFUSE OK
guard-selftest decision 256 GiB already past -> REFUSE OK
guard-selftest fee ignored would allow -> allow OK
guard-selftest fee included crosses the line -> REFUSE OK
guard-selftest unknown fee cannot decide -> allow OK
guard self-test OK
```

`./scripts/guard-attack.ps1` puts a `bq` shim first on `PATH`, uses a throwaway ledger, and reads
the call log, so "no target job was submitted" is observed rather than inferred:

```
harness: bq resolves to <tmp>\fleetiq_shim_5d380abc\bq.cmd
REFUSED: month-to-date spend could not be read: metadata is not a complete JSON array (truncated or partial).
  No target job was submitted.
attack malformed-metadata -> exit 2, payload calls 0, ledger rows 1 OK
REFUSED: month-to-date spend could not be read: metadata is not a complete JSON array (truncated or partial).
attack truncated-metadata -> exit 2, payload calls 0, ledger rows 1 OK
(unknown-fee line omitted: the text printed in this run is not recoverable)
REFUSED: project guard. month-to-date billed 260.02 GiB + cap 1.00 GiB > 250 GiB ceiling.
attack over-budget -> exit 2, payload calls 0, ledger rows 1 OK
REFUSED: project guard. month-to-date billed 249.00 GiB + cap 1.00 GiB > 250 GiB ceiling.
attack fee-crosses-ceiling -> exit 2, payload calls 0, ledger rows 1 OK
job fleetiq_20261124_184959_2728ff ok  billed 20.00 MiB  elapsed 29 ms  cap 1 GiB  sha256 90ca954a9feb
attack clean -> exit 0, payload calls 1, ledger rows 2 OK
guard attack OK - refusals happen before submission, and the fee changes the decision
```

The `fee-crosses-ceiling` case is the one that pins the fee: 248 GiB + a 1 GiB cap fits under 250
GiB, and it refuses anyway because the guard's own 1 GiB fee is added.

The `unknown-fee` case ran in this block with the same verdict (`exit 2, payload calls 0, ledger
rows 1`), but its printed text is not in any surviving log, so it is not quoted. Today that refusal
reads `REFUSED: the guard query's own billed bytes cannot be verified: <reason>.`

### S4c — the spend rule counts each byte once (2026-11-24)

One snapshot, one job:

```
all_billed,non_script_billed,script_parent_billed,child_billed,rollup_delta
209237049344,146820562944,62416486400,62416486400,0
```

`script_parent_billed - child_billed = 0`: a `SCRIPT` row is the rollup of its children, and
`rollup_delta` is the proof. `IFNULL(statement_type,'') <> 'SCRIPT'` therefore counts each billed
byte once (D20).

### S4d — a failed job bills, and its row is written (2026-11-24)

`SELECT ANY_VALUE(reject_rule) FROM bench.classification; ASSERT FALSE` under a 1 GiB cap:

```
Error in query string: Error processing job 'fleetiq-analytics-2026:fleetiq_20261124_063150_54b0cf': Query error: probe at [2:1]
job fleetiq_20261124_063150_54b0cf FAILED  billed 177.00 MiB  elapsed 6958 ms  cap 1 GiB (row written)
FAIL_EXIT=1
```

and `bq show -j` on the same id: `PARENT_TYPE=SCRIPT PARENT_BILLED=185597952`. Two earlier failures
billed `0` because their only statement was `SELECT COUNT(*)`, which scans no columns — that is
honest zero, not missing telemetry.

## S5 — datasets and location

`bq show --format=json --project_id=fleetiq-analytics-2026 <dataset>`:

```
bronze: datasetReference=fleetiq-analytics-2026.bronze location=US
silver: datasetReference=fleetiq-analytics-2026.silver location=US
gold:   datasetReference=fleetiq-analytics-2026.gold   location=US
bench:  datasetReference=fleetiq-analytics-2026.bench  location=US
```

**Readback:** exactly four datasets, each `location: US`, matching the public shard's location so
cross-dataset joins are legal.
