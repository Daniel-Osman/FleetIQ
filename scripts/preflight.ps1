#requires -Version 7
<#
  preflight.ps1 - storage admission for M-02a, before any CTAS.

  Metadata only: `bq ls` and `bq show --format=json`. This script never submits a query and never
  starts a job, so it costs nothing and belongs on every CTAS path (fresh, resume and -Phase all),
  not once per month. Acceptance: tasks/plan-m02a.md, step P1.

  What it proves, in order:
  1. Every object in bronze, silver, gold and bench is listed. A dataset whose list fails, parses as
     other than JSON, or comes back with zero objects is a refusal: an empty dataset is a failed
     listing, never a zero.
  2. Every listed object is read back with `bq show`. `numBytes` is logical bytes, never called
     physical. A TABLE with a missing, empty, non-numeric or negative `numBytes` is a refusal, and so
     is an unknown object type. A VIEW owns nothing; its numBytes reads as 0 and the line says so.
  3. Owned storage prints object by object, then as one total.
  4. A per-mart estimate prints, labelled `modelled, not measured`.
  5. Admission: owned + estimate + replacement + scratch + 0.5 GiB must not pass the 8 GiB bound.
     Replacement is the largest table's numBytes (a rebuild replaces one table); scratch is the same
     figure again for the injection copy. The arithmetic prints, not just the verdict.

  -SelfTest runs the parses and the threshold offline, with no bq call, and exits 0 only when every
  case prints OK. Exit codes: 0 fit, 1 self-test failure, 2 refusal.
#>
[CmdletBinding()]
param(
  [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$OutputEncoding = [Text.UTF8Encoding]::new($false)
try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch { }

$project = 'fleetiq-analytics-2026'
$datasets = @('bronze', 'silver', 'gold', 'bench')

# 8 GiB owned: the spec bound from tasks/plan-m02a.md ("Facts") and docs/decisions.md D32. The free
# tier is 10 GiB and is not the test; D29 retired the sandbox reading and overage is billable.
# 0.5 GiB is the reserve the plan asks for on top of replacement and scratch.
$boundGib = 8
$boundBytes = [long]$boundGib * 1GB
$reserveBytes = [long](512MB)
$script:boundBytes = $boundBytes
$script:reserveBytes = $reserveBytes
$script:inv = [cultureinfo]::InvariantCulture

# Mart row bounds declared by tasks/plan-m02a.md ("Facts", "Mart contracts") and pinned in
# docs/decisions.md D32: zone_daily is bounded by 1,827 service dates x 260 zones = 475,020 rows;
# zone_hour_profile 43,680; exec_daily 1,827; zone_dim 260. 100 bytes/row is D32's conservative
# per-row figure. These are modelled numbers, never a measurement, and every print says so.
$martRows = [ordered]@{
  'gold.zone_dim'          = 260
  'gold.exec_daily'        = 1827
  'gold.zone_daily'        = 475020
  'gold.zone_hour_profile' = 43680
}
$bytesPerRow = 100

function Format-Number {
  param([long]$Value)
  [string]::Format($script:inv, '{0:N0}', $Value)
}
function Format-Mib {
  param([long]$Value)
  [string]::Format($script:inv, '{0:N2}', ($Value / 1MB))
}
function Format-Gib {
  param([long]$Value)
  [string]::Format($script:inv, '{0:N2}', ($Value / 1GB))
}
function Get-Excerpt {
  param([string]$Text, [int]$Length = 300)
  if ([string]::IsNullOrWhiteSpace($Text)) { return '(no output)' }
  $flat = ($Text -replace '\s+', ' ').Trim()
  if ($flat.Length -le $Length) { return $flat }
  return $flat.Substring(0, $Length) + '...'
}
function Stop-Refusal {
  param([string]$Reason)
  Write-Host "REFUSED: $Reason" -ForegroundColor Red
  exit 2
}

# One object's metadata, typed and checked. Returns Ok=$false with a Reason rather than throwing, so
# the same function serves the live run and the self-test. Bytes is 0 for a VIEW by definition.
function ConvertFrom-TableMetadata {
  param([string]$Json)
  if ([string]::IsNullOrWhiteSpace($Json)) {
    return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = 'the payload is empty' }
  }
  $obj = $null
  try { $obj = ConvertFrom-Json -InputObject $Json -ErrorAction Stop } catch {
    return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = 'the payload is not JSON' }
  }
  if ($obj -isnot [pscustomobject]) {
    return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = 'the payload is not a JSON object' }
  }
  $type = ''
  if ($obj.PSObject.Properties['type'] -and $null -ne $obj.type) { $type = ([string]$obj.type).ToUpperInvariant() }
  if ([string]::IsNullOrWhiteSpace($type)) {
    return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = 'the payload names no object type' }
  }
  $isView = $false
  switch ($type) {
    'TABLE' { }
    'VIEW' { $isView = $true }
    'MATERIALIZED_VIEW' { $isView = $true }
    'EXTERNAL' { $isView = $true }
    default {
      return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = "unknown object type '$type'" }
    }
  }
  $prop = $obj.PSObject.Properties['numBytes']
  if ($null -eq $prop -or $null -eq $prop.Value) {
    if ($isView) {
      return [pscustomobject]@{ Ok = $true; Bytes = [long]0; IsView = $true; Reason = 'a view reports no numBytes; owned is 0' }
    }
    return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = 'a table reports no numBytes' }
  }
  $raw = $prop.Value
  $bytes = [long]0
  $parsed = $false
  if ($raw -is [string]) {
    $parsed = [long]::TryParse($raw, [ref]$bytes)
  } elseif ($raw -is [int] -or $raw -is [long]) {
    $bytes = [long]$raw
    $parsed = $true
  }
  if (-not $parsed) {
    return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = "numBytes is not an integer: '$raw'" }
  }
  if ($bytes -lt 0) {
    return [pscustomobject]@{ Ok = $false; Bytes = [long]0; IsView = $false; Reason = "numBytes is negative: $bytes" }
  }
  if ($isView) {
    return [pscustomobject]@{ Ok = $true; Bytes = [long]0; IsView = $true; Reason = "a view reports numBytes '$raw'; owned is 0" }
  }
  return [pscustomobject]@{ Ok = $true; Bytes = $bytes; IsView = $false; Reason = '' }
}

# Admission arithmetic. Pass only when the whole sum stays at or under the bound.
function Test-StorageBound {
  param(
    [long]$Owned,
    [long]$Estimate,
    [long]$Replacement,
    [long]$Scratch,
    [long]$Reserve = $script:reserveBytes,
    [long]$Bound = $script:boundBytes
  )
  $used = [long]0
  $used = $Owned + $Estimate + $Replacement + $Scratch + $Reserve
  [pscustomobject]@{ Ok = ($used -le $Bound); Used = $used; Bound = $Bound }
}

# One metadata-only bq call. The command text is kept so the caller can print the readback.
function Invoke-BqMetadata {
  param([string[]]$Arguments)
  $code = -1
  $text = ''
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $text = (& bq @Arguments 2>&1 | ForEach-Object { "$_" }) -join [Environment]::NewLine
    $code = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $prev
  }
  [pscustomobject]@{
    Command  = ('bq ' + ($Arguments -join ' '))
    ExitCode = $code
    Text     = $text
  }
}

# ---------------------------------------------------------------------------------------------
# Offline self-test: parses and thresholds only, no bq call.
# ---------------------------------------------------------------------------------------------
if ($SelfTest) {
  $cases = @(
    @{ Name = 'valid TABLE payload parses'; Check = {
        $r = ConvertFrom-TableMetadata -Json '{"type":"TABLE","numBytes":"185525995"}'
        $r.Ok -and ($r.Bytes -eq 185525995) -and (-not $r.IsView)
      } }
    @{ Name = 'VIEW payload with no numBytes parses as 0'; Check = {
        $r = ConvertFrom-TableMetadata -Json '{"type":"VIEW"}'
        $r.Ok -and ($r.Bytes -eq 0) -and $r.IsView
      } }
    @{ Name = 'VIEW payload with numBytes 0 parses as 0'; Check = {
        $r = ConvertFrom-TableMetadata -Json '{"type":"VIEW","numBytes":"0"}'
        $r.Ok -and ($r.Bytes -eq 0) -and $r.IsView
      } }
    @{ Name = 'empty payload refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json '').Ok
      } }
    @{ Name = 'garbage payload refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json 'not json at all').Ok
      } }
    @{ Name = 'bare number payload refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json '1234').Ok
      } }
    @{ Name = 'TABLE with no numBytes refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json '{"type":"TABLE"}').Ok
      } }
    @{ Name = 'non-numeric numBytes refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json '{"type":"TABLE","numBytes":"lots"}').Ok
      } }
    @{ Name = 'empty numBytes refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json '{"type":"TABLE","numBytes":""}').Ok
      } }
    @{ Name = 'negative numBytes refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json '{"type":"TABLE","numBytes":"-1"}').Ok
      } }
    @{ Name = 'unknown object type refuses'; Check = {
        -not (ConvertFrom-TableMetadata -Json '{"type":"MODEL","numBytes":"1"}').Ok
      } }
    @{ Name = 'owned + estimate under bound passes'; Check = {
        (Test-StorageBound -Owned 1073741824 -Estimate 268435456 -Replacement 107374182 -Scratch 107374182 -Reserve 536870912 -Bound 8589934592).Ok
      } }
    @{ Name = 'owned + estimate over bound refuses'; Check = {
        -not (Test-StorageBound -Owned 7516192768 -Estimate 1073741824 -Replacement 0 -Scratch 0 -Reserve 536870912 -Bound 8589934592).Ok
      } }
    @{ Name = 'exactly at bound passes'; Check = {
        (Test-StorageBound -Owned 8589934592 -Estimate 0 -Replacement 0 -Scratch 0 -Reserve 0 -Bound 8589934592).Ok
      } }
    @{ Name = 'one byte past bound refuses'; Check = {
        -not (Test-StorageBound -Owned 8589934592 -Estimate 1 -Replacement 0 -Scratch 0 -Reserve 0 -Bound 8589934592).Ok
      } }
    @{ Name = 'scratch and reserve count toward the bound'; Check = {
        -not (Test-StorageBound -Owned 7516192768 -Estimate 0 -Replacement 0 -Scratch 1073741824 -Reserve 536870912 -Bound 8589934592).Ok
      } }
  )
  $failed = 0
  foreach ($case in $cases) {
    $ok = $false
    try { $ok = [bool](& $case.Check) } catch { $ok = $false }
    if ($ok) {
      Write-Host ('self-test  {0,-56} OK' -f $case.Name)
    } else {
      $failed++
      Write-Host ('self-test  {0,-56} FAIL' -f $case.Name) -ForegroundColor Red
    }
  }
  if ($failed -gt 0) {
    Write-Host "preflight self-test FAIL ($failed)"
    exit 1
  }
  Write-Host 'preflight self-test OK'
  exit 0
}

# ---------------------------------------------------------------------------------------------
# Live run: metadata only. Any doubt is a refusal, never a zero.
# ---------------------------------------------------------------------------------------------
try {
  if (-not (Get-Command bq -ErrorAction SilentlyContinue)) {
    Stop-Refusal 'bq is not on PATH, so neither the table list nor numBytes is known'
  }

  Write-Host 'preflight - storage admission for M-02a (metadata only, never a query)'
  Write-Host "project $project; bound $boundGib GiB; reserve $(Format-Gib $reserveBytes) GiB"

  $owned = [long]0
  $largestName = ''
  $largestBytes = [long]0
  $objects = 0

  foreach ($ds in $datasets) {
    $ls = Invoke-BqMetadata -Arguments @('ls', '--format=json', "--project_id=$project", $ds)
    Write-Host ''
    Write-Host $ls.Command
    if ($ls.ExitCode -ne 0) {
      Stop-Refusal "bq ls $ds exited $($ls.ExitCode), so its table list is unknown: $(Get-Excerpt $ls.Text)"
    }
    $list = $null
    try { $list = ConvertFrom-Json -InputObject $ls.Text -ErrorAction Stop } catch {
      Stop-Refusal "bq ls $ds did not return JSON: $(Get-Excerpt $ls.Text)"
    }
    $items = @()
    if ($null -ne $list) { $items = @($list) }
    if ($items.Count -eq 0) {
      Stop-Refusal "bq ls $ds returned zero objects; an empty dataset means the listing failed"
    }
    Write-Host "  $($items.Count) object(s)"

    foreach ($item in $items) {
      $tableId = ''
      if ($null -ne $item.PSObject.Properties['tableReference'] -and $null -ne $item.tableReference.PSObject.Properties['tableId']) {
        $tableId = [string]$item.tableReference.tableId
      }
      if ([string]::IsNullOrWhiteSpace($tableId)) {
        Stop-Refusal "bq ls $ds returned an object with no table id: $(Get-Excerpt (ConvertTo-Json -InputObject $item -Compress -Depth 4))"
      }
      $full = "$ds.$tableId"
      $show = Invoke-BqMetadata -Arguments @('show', '--format=json', "--project_id=$project", $full)
      if ($show.ExitCode -ne 0) {
        Stop-Refusal "bq show $full exited $($show.ExitCode), so its numBytes is unknown: $(Get-Excerpt $show.Text)"
      }
      $meta = ConvertFrom-TableMetadata -Json $show.Text
      if (-not $meta.Ok) {
        Stop-Refusal "bq show ${full}: $($meta.Reason)"
      }
      $objects++
      $owned += $meta.Bytes
      if ($meta.IsView) {
        Write-Host ("  {0} -> VIEW numBytes {1} B  (view owns nothing; absent or 0 numBytes reads as 0)" -f $show.Command, (Format-Number $meta.Bytes))
      } else {
        Write-Host ("  {0} -> TABLE numBytes {1} B" -f $show.Command, (Format-Number $meta.Bytes))
        if ($meta.Bytes -gt $largestBytes) {
          $largestBytes = $meta.Bytes
          $largestName = $full
        }
      }
    }
  }

  Write-Host ''
  Write-Host "owned total: $(Format-Number $owned) B ($(Format-Mib $owned) MiB, $(Format-Gib $owned) GiB) over $objects object(s)"

  $estimate = [long]0
  Write-Host ''
  Write-Host 'modelled per-mart estimate (modelled, not measured - 100 B/row; tasks/plan-m02a.md, D32):'
  foreach ($mart in $martRows.Keys) {
    $rows = [long]$martRows[$mart]
    $martBytes = $rows * $bytesPerRow
    $estimate += $martBytes
    Write-Host ('  {0,-24} {1,8} rows x {2} B = {3,12} B' -f $mart, $rows, $bytesPerRow, (Format-Number $martBytes))
  }
  Write-Host "  estimate total: $(Format-Number $estimate) B ($(Format-Mib $estimate) MiB, $(Format-Gib $estimate) GiB)"

  $replacement = $largestBytes
  $scratch = $largestBytes
  Write-Host ''
  if ($largestName) {
    Write-Host "replacement: $largestName $(Format-Number $replacement) B (a rebuild replaces one table)"
  } else {
    Write-Host 'replacement: 0 B (no TABLE in the four datasets, so no table to replace)'
  }
  Write-Host "scratch:     $(Format-Number $scratch) B (the same figure again, for the injection copy)"
  Write-Host "reserve:     $(Format-Number $reserveBytes) B ($(Format-Gib $reserveBytes) GiB headroom)"

  $verdict = Test-StorageBound -Owned $owned -Estimate $estimate -Replacement $replacement -Scratch $scratch
  Write-Host ("storage arithmetic: {0} + {1} + {2} + {3} + {4} = {5} B of {6} B bound" -f `
      (Format-Number $owned), (Format-Number $estimate), (Format-Number $replacement), `
      (Format-Number $scratch), (Format-Number $reserveBytes), (Format-Number $verdict.Used), `
      (Format-Number $verdict.Bound))
  if (-not $verdict.Ok) {
    Stop-Refusal ("owned + estimate + replacement + scratch + 0.5 GiB = {0} B, past the {1} B ({2} GiB) bound" -f `
        (Format-Number $verdict.Used), (Format-Number $verdict.Bound), $boundGib)
  }
  Write-Host "storage owned $(Format-Gib $owned) GiB + estimate $(Format-Gib $estimate) GiB <= $boundGib GiB OK"
  exit 0
} catch {
  Write-Host "REFUSED: preflight stopped: $($_.Exception.Message)" -ForegroundColor Red
  exit 2
}
