#requires -Version 7
<#
  build.ps1 — runs the DDL in order through the capped wrapper and prints the numbers.
  Freezing those numbers into evals/cases.psd1 is a separate, recorded step (S7): the
  rule-table pass is the authority, so the file is written from its output, never tuned.

  Phase takes one value or a comma list: -Phase bronze,silver,gold.
  The classification view and the fixture view are both rendered from
  sql/silver/silver_classify_body.sql, so the rule logic exists in exactly one file.

  gold builds four CTAS marts, zone_dim first because the other two join it. Admission runs on
  every CTAS path: fresh, resume and -Phase all all reach preflight.ps1 before each table, and a
  refusal aborts the phase before any job is submitted.
#>
[CmdletBinding()]
param([string[]]$Phase = @('all'))

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$bq = Join-Path $PSScriptRoot 'bq.ps1'
$valid = @('bronze','silver','gold','all')
$phases = @($Phase | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ -ne '' })
$bad = @($phases | Where-Object { $valid -notcontains $_ })
if ($bad.Count -gt 0) { throw "unknown phase: $($bad -join ', ') (use bronze, silver, gold, all, or a comma list)" }
if ($phases -contains 'all') { $phases = @('bronze','silver','gold') }

function RunSql([string]$rel, [double]$gib) {
  Write-Host "`n== $rel" -ForegroundColor Cyan
  $rows = & $bq run (Join-Path $root $rel) -MaxGiB $gib
  if ($LASTEXITCODE -ne 0) { throw "failed: $rel" }
  return $rows
}

function RenderView([string]$name, [string]$target, [string]$source) {
  $rel = "sql/_rendered/$name.sql"
  $path = Join-Path $root $rel
  New-Item -ItemType Directory -Force -Path (Split-Path $path) | Out-Null
  $body = (Get-Content (Join-Path $root 'sql/silver/silver_classify_body.sql') -Raw)
  $body = $body.Replace('__TARGET__', $target).Replace('__SOURCE__', $source)
  Set-Content -Path $path -Value $body -NoNewline
  return $rel
}

if ($phases -contains 'bronze') {
  RunSql 'sql/bronze/bronze_yellow_trips.sql' 1 | Out-Null
}

if ($phases -contains 'silver') {
  # one definition, two targets: production view over bronze, fixture view over the 15 rows
  $prod = RenderView 'classified_view' 'fleetiq-analytics-2026.silver.yellow_trips_classified' 'fleetiq-analytics-2026.bronze.yellow_trips_all'
  RunSql $prod 1 | Out-Null
  RunSql 'sql/silver/silver_yellow_trips_clean.sql' 1 | Out-Null
  RunSql 'sql/tests/fixture/fixture_load.sql' 1 | Out-Null
  $fixture = RenderView 'fixture_classified_view' 'fleetiq-analytics-2026.bench.fixture_classified' 'fleetiq-analytics-2026.bench.rule_fixture'
  RunSql $fixture 1 | Out-Null
  # One bronze pass (18.25 GiB with column pruning) into bench.classification; the seven counters
  # and both gold tables come out of that same pass (D10, D12).
  RunSql 'sql/silver/silver_build.sql' 60 | Out-Null

  Write-Host "`n== counters from the rule-table pass" -ForegroundColor Cyan
  & $bq run (Join-Path $root 'sql/silver/silver_reject_counts_print.sql') -MaxGiB 1

  Write-Host "`n== facts" -ForegroundColor Cyan
  & $bq run (Join-Path $root 'sql/gold/gold_build_facts_print.sql') -MaxGiB 1
}

if ($phases -contains 'gold') {
  # Admission is metadata only: no query, no job, no bytes. It runs before the first CTAS and before
  # every later one, so fresh, resume and -Phase all meet the same check. A refusal aborts the phase
  # before anything is submitted, and a CTAS is atomic per table, so a stop leaves the landed marts
  # whole and no half table behind.
  function Assert-Admission([string]$step) {
    Write-Host "`n== preflight before $step" -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot 'preflight.ps1')
    if ($LASTEXITCODE -ne 0) { throw "preflight refused before $step (exit $LASTEXITCODE); no CTAS was submitted" }
  }

  # numRows is table metadata: reading it costs no bytes and starts no job. An absent or non-numeric
  # count is a failure, never a zero, so a mart cannot pass on an invented number.
  function Get-RowCount([string]$full) {
    $raw = & bq show --format=json '--project_id=fleetiq-analytics-2026' $full 2>&1
    if ($LASTEXITCODE -ne 0) { throw "bq show $full exited $LASTEXITCODE" }
    $obj = $null
    try { $obj = (($raw | ForEach-Object { "$_" }) -join "`n") | ConvertFrom-Json -ErrorAction Stop } catch {
      throw "bq show $full did not return a JSON object"
    }
    $value = "$($obj.numRows)"
    $n = [int64]0
    if (-not [int64]::TryParse($value, [ref]$n)) { throw "bq show $full reports no numeric numRows: '$value'" }
    return $n
  }

  # zone_dim first: it proves one row per zone id and both other marts join it.
  Assert-Admission 'gold.zone_dim'
  RunSql 'sql/gold/gold_zone_dim.sql' 25 | Out-Null
  $n = Get-RowCount 'gold.zone_dim'
  if ($n -ne 260) { throw "zone_dim $n rows, expected 260 (tasks/plan-m02a.md, M1)" }
  Write-Host 'zone_dim 260 OK' -ForegroundColor Green

  Assert-Admission 'gold.exec_daily'
  RunSql 'sql/gold/gold_exec_daily.sql' 25 | Out-Null
  $n = Get-RowCount 'gold.exec_daily'
  if ($n -le 0) { throw 'exec_daily returned 0 days' }
  Write-Host "exec_daily $n days OK" -ForegroundColor Green

  Assert-Admission 'gold.zone_daily'
  RunSql 'sql/gold/gold_zone_daily.sql' 25 | Out-Null
  $n = Get-RowCount 'gold.zone_daily'
  if ($n -le 0) { throw 'zone_daily returned 0 rows' }
  Write-Host "zone_daily $n rows OK" -ForegroundColor Green

  Assert-Admission 'gold.zone_hour_profile'
  RunSql 'sql/gold/gold_zone_hour_profile.sql' 25 | Out-Null
  $n = Get-RowCount 'gold.zone_hour_profile'
  if ($n -le 0) { throw 'zone_hour_profile returned 0 rows; an empty profile cannot pass' }
  if ($n -gt 43680) { throw "zone_hour_profile $n rows, past the 43,680 sparse bound" }
  Write-Host "zone_hour_profile $n <= 43680 rows OK" -ForegroundColor Green
}
