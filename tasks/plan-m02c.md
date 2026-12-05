# Plan - M-02c: Data Studio specs, chart by chart

> Partly superseded by D38 (2026-12-05): the canvas-line assertions in V4 and in the acceptance criteria below describe the state at M-02c close and no longer hold. The specs' canvas line now reads `NOT BUILT`; see D38.

**Status: `approved`, revision 3.** Docs-only: no query, no job, no spend, no canvas. There is no risk path, so the default tier applied - `helm/plan-reviewer`, **one revision, then Daniel**. Round 2 returned findings; all are applied in this revision. Daniel closed the gate on 2026-12-04 without a third review, so the build starts from this text. This file is not a promise: neither doc exists yet, no report has been built, and no number below is measured by this slice. M-02a's marts are live; M-02a closed **UNPROVEN, no defect**, and M-02b is closed with `bench PASS` withheld (D37), so this prose describes fields `docs/model/dictionary.md` verified against the live schema.

Roadmap: `tasks/plan-m02.md` §"M-02c - Data Studio specs, chart by chart". Inputs:
`docs/specs/SPEC-executive-command-center.md` §"Decisions it must answer" and
`docs/specs/SPEC-geographic-demand-intelligence.md` §"Decisions it must answer"; field truth
`docs/model/dictionary.md` (verified 2026-12-02: `gold.exec_daily` 9, `gold.zone_daily` 8,
`gold.zone_hour_profile` 7, `gold.zone_dim` 5 fields).

## Deliverables - exactly two files

| File | Charts | Input |
|---|---|---|
| `docs/looker/01-executive-command-center.md` | six, one per command-center decision row, same order, numbered 1-6 | `SPEC-executive-command-center.md` §"Decisions it must answer"; `gold.exec_daily` |
| `docs/looker/02-geographic-demand-intelligence.md` | six, one per geographic decision row, same order, numbered 1-6 | `SPEC-geographic-demand-intelligence.md` §"Decisions it must answer"; `gold.zone_daily`, `gold.zone_hour_profile` |

Nothing else is written: no README, no index, no `tasks/todo.md` row, no `NOW.md` edit, no code or SQL.

## Chart contract - every chart, no exception

1. Heading `### Chart N - <name>`, N 1-6 in spec order, then a two-column table whose first cells are
   exactly `Mart`, `Fields`, `Aggregation`, `Filter`, `Chart type`, `Decision answered`, in that order.
2. The `Mart` row is one plain, fully qualified mart name, never backticked, so the field check can
   read it: `gold.exec_daily` in doc 01; `gold.zone_daily` or `gold.zone_hour_profile` per chart in
   doc 02.
3. `Fields` names only columns of that chart's own mart, spelled as `dictionary.md` spells them. No new
   field and no derived column called stored: YoY %, share %, z-score, month and weekday are report
   calculations, and `Aggregation` says so. Backticks mark columns only, and a backticked token is a
   bare column name: write SUM(`trips`), never `SUM(trips)`. The mart name stays plain. V3 fails any
   backticked token that is not entirely `[a-z][a-z0-9_]*`, then checks it against that chart's mart.
4. Ratios are written `SUM(a) / SUM(b)` and computed from sums. `avg_fare` is never an input to an
   average; a rate is `SUM(gross_fare) / SUM(trips)` (`dictionary.md` §`gold.exec_daily`).
5. `Filter` names the report control and its field, e.g. a date range on `service_date`. Every column
   a filter uses must also appear in that chart's `Fields` row; a chart that filters on a column it
   does not list is a gap.
6. `Chart type` is the spec's type with the Data Studio control named; `Decision answered` quotes
   the spec row's question verbatim, in quotation marks and never backticked.

### Doc 01 - `gold.exec_daily`

| # | Heading | Mart | Fields | Aggregation | Filter | Chart type |
|---|---|---|---|---|---|---|
| 1 | Volume and YoY change | gold.exec_daily | `service_date`, `trips` | SUM(`trips`) for the month and the same month a year earlier; YoY % = (SUM(`trips`) - prior) / prior, report calc | date range on `service_date`, two complete years | KPI scorecard |
| 2 | Seasonality by month and year | gold.exec_daily | `service_date`, `trips` | SUM(`trips`) by month and year derived from `service_date`, month and year are report calcs | date range on `service_date`, all five years by default | line |
| 3 | Trips and average fare | gold.exec_daily | `service_date`, `trips`, `gross_fare` | SUM(`trips`); average fare = SUM(`gross_fare`) / SUM(`trips`); both axes labelled | date range on `service_date` | combo, dual axis |
| 4 | Anomalous days | gold.exec_daily | `service_date`, `trips` | z = (daily SUM(`trips`) - same-weekday mean) / same-weekday SD; report calc, not a field | date range on `service_date` | table |
| 5 | Weekday and weekend mix | gold.exec_daily | `service_date`, `trips` | weekday from `service_date` (report calc); SUM(`trips`) / COUNT(DISTINCT `service_date`) per weekday; weekend = Sat+Sun by pickup date | date range on `service_date` | bar |
| 6 | Gross total for the period | gold.exec_daily | `service_date`, `gross_total` | SUM(`gross_total`) over the range; the mart's day grain is not the chart grain | date range on `service_date` | scorecard |

### Doc 02 - `gold.zone_daily`, `gold.zone_hour_profile`

| # | Heading | Mart | Fields | Aggregation | Filter | Chart type |
|---|---|---|---|---|---|---|
| 1 | Pickup concentration | gold.zone_daily | `service_date`, `zone_id`, `zone_name`, `centroid_lat`, `centroid_lng`, `trips` | SUM(`trips`) per zone; bubble size = that sum | date range on `service_date` | bubble map on the lat/lng pair |
| 2 | Borough share by month | gold.zone_daily | `service_date`, `borough`, `trips` | SUM(`trips`) by borough and month; month derived from `service_date` (report calc); share = borough sum / SUM(`trips`) over all boroughs, report calc | date range on `service_date` | bar + share % |
| 3 | Hour by weekday | gold.zone_hour_profile | `zone_id`, `borough`, `day_of_week`, `hour_of_day`, `trips` | SUM(`trips`) per cell | `zone_id` filter, or `borough`; no date control exists | heatmap 7 x 24 |
| 4 | Fastest-growing zones | gold.zone_daily | `service_date`, `zone_id`, `zone_name`, `trips` | SUM(`trips`) per zone per year; year derived from `service_date` (report calc); YoY = (this - prior) / prior, report calc; floor applies to SUM(`trips`) per zone over the range, as a report parameter | date range on `service_date` + volume floor | ranked table |
| 5 | Busy but low-earning zones | gold.zone_daily | `service_date`, `zone_id`, `zone_name`, `trips`, `gross_fare` | X = SUM(`trips`); Y = SUM(`gross_fare`) / SUM(`trips`) | date range on `service_date` | scatter |
| 6 | Zone peak hour vs the city | gold.zone_hour_profile | `zone_id`, `zone_name`, `day_of_week`, `hour_of_day`, `trips` | SUM(`trips`) per hour for one zone beside the city total per hour | `zone_id` filter | small multiples |

## Product name and canvas status

D9 (`docs/decisions.md:13`) records **Data Studio** as the current product name (April 2026 rename),
checked against `https://docs.cloud.google.com/data-studio/welcome` on 2026-11-21. Both docs use that
one name; the old name appears nowhere in them.

Each doc carries one plain line, no code span: `Data Studio - checked <url> <date>`. B1 fetches
`https://docs.cloud.google.com/data-studio/welcome` live and writes the URL it fetched and today's
date; memory and a URL from another slice do not count. If a live fetch is unavailable, B1 may write
D9's recorded check instead - the same URL and the date `2026-11-21` - and must then add this sentence
beside it: "Date is D9's recorded check, not a fetch today." It never invents a fetch it did not make.

B1 stops and asks only if the live page does not call the product **Data Studio**. It never writes two
names.

Each doc also carries, byte for byte on its own line:

```
Canvas: UNVERIFIED - no report has been built.
```

That single sentence is the only status line either doc states, and V4 asserts it exactly. Both docs
say that the billing link (D29) only makes a connection possible - it verifies nothing.

## "What this report cannot show" - per doc

- Both docs: completed trips are not total demand (source material §5; geographic spec §Objective): the marts hold accepted trips only. Silver rejected 7,194,215 rows under the ordered rules (frozen M-01 counter, `evals/cases.psd1`), so no chart is a demand figure.
- Both docs: zones 264/265 ("Unknown"/"N/A") are dropped at silver and counted: `gold.reject_summary` rule reject_unknown_zone_bucket = 3,527,294 rows over the five years (frozen M-01 counter); doc 02 adds that the map understates the fringe.
- Doc 02: pickup side only - `gold.zone_daily` has no dropoff zone, so a trip counts once, in its
  origin zone and never in its destination (`dictionary.md` §`gold.zone_daily`).
- Doc 02: `gold.zone_hour_profile` carries no date, so its hour charts cannot be sliced by month; it
  is the whole range, summed (`dictionary.md` §`gold.zone_hour_profile`).
- Doc 02: the map plots centroids, not polygons (`centroid_lat`/`centroid_lng`); the connector's
  polygon path stays unverified (geographic spec §Mart contract).

## Tasks

| # | Task | Acceptance | Verify | Files |
|---|---|---|---|---|
| B1 | Fetch the product name; open both docs | live fetch of `https://docs.cloud.google.com/data-studio/welcome`; both files created with title, status, one product line and the canvas sentence. If no live fetch is available, the product line carries D9's 2026-11-21 date and the sentence saying the date is D9's | V0, V4 | both docs |
| B2 | Write doc 01 | six charts, contract applied, order 1-6 from the command-center spec; honesty section | V0, V1, V2, V3 | `01-executive-command-center.md` |
| B3 | Write doc 02 | six charts, contract applied; heatmap has no date filter; centroid and 264/265 caveats | V0, V1, V2, V3 | `02-geographic-demand-intelligence.md` |
| B4 | Static checks | V0-V4 all pass; the block prints five OK lines and exits 0; zero backticked non-fields, per chart and per mart | V0-V4 block, quoted with its exit status | both docs |
| B5 | Review | fresh read against both specs and the dictionary; every chart answers its row, each `Decision answered` cell quoting its spec row; only the two files changed. Scope the check: `git status --porcelain -uall docs/looker/` names exactly the two doc paths - a collapsed `?? docs/looker/` is a FAIL, because it hides a third file. Pre-existing entries elsewhere (` M NOW.md`, the five untracked files under `sql/_rendered/bench/` - `arm_a.sql`, `arm_b.sql`, `drop_twin.sql`, `leftover_drop.sql`, `witness.sql`, which `-uall` lists one per line and never as the collapsed directory - and `?? tasks/plan-m02c.md`) are outside this slice and stay uncommitted | `git status --porcelain -uall docs/looker/` plus the reviewer verdict | both docs |

V0-V4 below are the whole verify, one block, run from the repo root, offline, with no `bq` and no
network. V0 gates existence first, so no later check can pass on a missing doc. Each check prints one
line; the block exits 1 if any line says FAIL, so B4 quotes the five lines and one exit status.

```powershell
# V0 - exactly the two deliverables exist; no third file anywhere under docs/looker
$docs = @('docs/looker/01-executive-command-center.md','docs/looker/02-geographic-demand-intelligence.md')
$fail = $false
$miss = @($docs | Where-Object { -not (Test-Path $_) })
$have = @(); if (Test-Path docs/looker) { $root = (Resolve-Path docs/looker).Path; $have = @(Get-ChildItem docs/looker -File -Recurse | ForEach-Object { $_.FullName.Substring($root.Length + 1) } | Sort-Object) }
$want = @($docs | ForEach-Object { Split-Path $_ -Leaf } | Sort-Object)
if ($miss) { 'FAIL missing ' + ($miss -join ','); $fail = $true } elseif (($have -join ',') -ne ($want -join ',')) { 'FAIL files ' + ($have -join ','); $fail = $true } else { 'two docs exactly OK' }
# V1 - six headings per doc, numbered 1-6 in order
$bad = @(); foreach ($d in $docs) { if (-not (Test-Path $d)) { $bad += "$d missing"; continue }; $n = @(Select-String -Path $d -Pattern '^### Chart (\d+) - ' | ForEach-Object { $_.Matches[0].Groups[1].Value }); if (($n -join ',') -ne '1,2,3,4,5,6') { $bad += "$d=$($n -join ',')" } }; if ($bad) { 'FAIL headings ' + ($bad -join '; '); $fail = $true } else { 'headings 1-6 x2 OK' }
# V2 - each of the six table labels appears six times per doc
$l = 'Mart','Fields','Aggregation','Filter','Chart type','Decision answered'; $bad = @(); foreach ($d in $docs) { if (-not (Test-Path $d)) { $bad += "$d missing"; continue }; foreach ($x in $l) { $k = @(Select-String -Path $d -Pattern ('^\| ' + [regex]::Escape($x) + ' \|')).Count; if ($k -ne 6) { $bad += "$d $x=$k" } } }; if ($bad) { 'FAIL labels ' + ($bad -join '; '); $fail = $true } else { 'labels 6x6 OK' }
# V3 - every backticked token in a chart block is a bare column of that block's own Mart
$f = @{}; $m = $null; foreach ($line in Get-Content docs/model/dictionary.md) { if ($line -match '^## `gold\.([a-z_]+)`') { $m = $Matches[1]; $f[$m] = @() } elseif ($m -and $line -match '^\| `([a-z_]+)` \|') { $f[$m] += $Matches[1] } }
$bad = @(); foreach ($d in $docs) { if (-not (Test-Path $d)) { $bad += "$d missing"; continue }; $txt = Get-Content $d -Raw; foreach ($b in [regex]::Matches($txt, '(?ms)^### Chart (\d+) - [^\n]*\n.*?(?=^#{2,3} |\z)')) { $n = $b.Groups[1].Value; $mm = [regex]::Match($b.Value, '(?m)^\| Mart \| ([a-z_.]+) \|'); if (-not $mm.Success) { $bad += "$d chart $n no Mart"; continue }; $mart = $mm.Groups[1].Value -replace '^gold\.',''; if (-not $f.ContainsKey($mart)) { $bad += "$d chart $n mart $mart"; continue }; $tok = @([regex]::Matches($b.Value, '`([^`\r\n]+)`') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique -CaseSensitive); $shape = @($tok | Where-Object { $_ -cnotmatch '^[a-z][a-z0-9_]*$' }); if ($shape) { $bad += "$d chart $n token-shape=$($shape -join ',')" }; $col = @($tok | Where-Object { $_ -cmatch '^[a-z][a-z0-9_]*$' }); $x = @($col | Where-Object { $_ -cnotin $f[$mart] }); if ($x) { $bad += "$d chart $n $mart=$($x -join ',')" }; $fr = [regex]::Match($b.Value, '(?m)^\| Fields \| (.+)$'); $tr = [regex]::Match($b.Value, '(?m)^\| Filter \| (.+)$'); if ($fr.Success -and $tr.Success) { $fp = @([regex]::Matches($fr.Groups[1].Value, '`([a-z][a-z0-9_]*)`') | ForEach-Object { $_.Groups[1].Value }); $tp = @([regex]::Matches($tr.Groups[1].Value, '`([a-z][a-z0-9_]*)`') | ForEach-Object { $_.Groups[1].Value }); $o = @($tp | Where-Object { $_ -cnotin $fp } | Sort-Object -Unique); if ($o) { $bad += "$d chart $n filter-not-listed=$($o -join ',')" } } } }; if ($bad) { 'FAIL fields ' + ($bad -join '; '); $fail = $true } else { 'per-mart field parity and filter columns OK' }
# V4 - one product line; the exact canvas sentence; no canvas VERIFIED or live claim
$s = 'Canvas: UNVERIFIED - no report has been built.'; $bad = @(); foreach ($d in $docs) { if (-not (Test-Path $d)) { $bad += "$d missing"; continue }; $t = Get-Content $d; $p = @($t | Where-Object { $_ -match '^Data Studio - checked https://\S+ \d{4}-\d{2}-\d{2}$' }).Count; $c = @($t | Where-Object { $_ -ceq $s }).Count; $v = @($t | Where-Object { $_ -match '(?i)^\s*Canvas\b' -and $_ -ne $s }).Count; $l = @($t | Where-Object { $_ -match '(?i)\bcanvas\b' -and $_ -match '(?i)\b(VERIFIED|live)\b' -and $_ -ne $s }).Count; if ($p -ne 1 -or $c -ne 1 -or $v -ne 0 -or $l -ne 0) { $bad += "$d product=$p canvas=$c extra=$v claim=$l" } }; if ($bad) { 'FAIL status ' + ($bad -join '; '); $fail = $true } else { 'product x1, canvas sentence x1 OK' }
if ($fail) { exit 1 }
```

## Out of scope

Any `bq` query or job and any spend; creating the Data Studio report or canvas; publishing or sharing it; forecasting; reject-rule changes; a silver or gold rebuild; a schema change; a new table; commit or push. The pre-existing working-tree entries named in B5 are not this slice's work and are not touched.

## Risks

| Risk | Handled by |
|---|---|
| Dual axis on trips and average fare can mislead | both axes labelled; chart 3 states the two units and the fare is a sum-derived ratio |
| YoY needs five years in one view while the reader may want a slicer | doc 01 names the date control and both windows; the fixed-window-versus-slicer call stays Daniel's at canvas time (command-center spec §Open questions) |
| A chart names another mart's column, or filters on a column it omits | contract §3 and §5; V3 reads each chart's `Mart` row and checks that block's backticked tokens against that mart's own dictionary section only |
| Heatmap cell size 7 x 24 versus per-zone multiples | chart 3 is the 7 x 24 heatmap, chart 6 the per-zone small multiples; both specified, neither replaces the other |
| Centroid map understates the fringe because 264/265 are dropped | honesty section carries the exclusion and its frozen count; no polygon claim |
| A doc passes while the canvas is claimed live | V4 asserts the exact `Canvas: UNVERIFIED - no report has been built.` line once and fails any other canvas line or any canvas `VERIFIED`/live claim |
| The product name changes again | one checked line from a live fetch, re-fetched at build; no memory |

## Evidence

The two docs are the record; B1-B5 quote V0-V4 output and the B5 verdict. No capture file is added.
