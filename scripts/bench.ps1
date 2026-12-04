#requires -Version 7
<#
  bench.ps1 — M-02b partition-pruning benchmark. Owned by tasks/plan-m02b.md.

  -SelfTest  offline: the selection row, the spend arithmetic, the result/metadata parsers and the
             refusal/drop/spend verdicts. No BigQuery, 0 bytes.
  -Twin      live B2: admission, the twin at a 256 MiB cap, typed assertions, post-build preflight.
  -Arms      live B3: verify the recorded selection, then both arms cache-off at 128 MiB each.
  -Attack    offline B4: a bq shim and a throwaway ledger prove the guard fee, the cleanup reserve
             and the unreadable-bill rule. No BigQuery, 0 bytes.
  -Run       the whole live slice in one process: selection, twin, arms, refusal probe, drop,
             witness, spend. Never the default; it runs only when you pass -Run.

  Exit codes: 0 pass, 1 self-test/attack failure, 2 refusal.
#>
[CmdletBinding()]
param(
  [switch]$SelfTest,
  [switch]$Twin,
  [switch]$Arms,
  [switch]$Attack,
  [switch]$Run,
  [string]$SelectJob = '',
  [string]$FirstDay = '',
  [string]$LastDay = '',
  [string]$TripRows = ''
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

# --- the plan's spend constants (tasks/plan-m02b.md §Spend) ----------------------------------
$script:BenchTotalMiB = [int64]2048
$script:BenchCleanupReserveMiB = [int64]256
$script:GuardFeeMiB = [int64]100

# --- selection: one well-formed row, or a refusal -------------------------------------------
function ConvertFrom-SelectionRows($Rows) {
  # Returns @{ ok = $true; month; firstDay; lastDay; trip_rows } or @{ ok = $false; reason }.
  # The count is read from metadata as text, so a number and a numeric string both parse.
  # The column is trip_rows, not rows: rows is a reserved keyword in BigQuery.
  $list = @($Rows | Where-Object { $null -ne $_ })
  if ($list.Count -eq 0) { return @{ ok = $false; reason = 'the selection returned no row' } }
  if ($list.Count -gt 1) { return @{ ok = $false; reason = "the selection returned $($list.Count) rows, expected exactly 1" } }
  $row = $list[0]

  $month = "$($row.month)"
  if ($month -notmatch '^[0-9]{4}-(0[1-9]|1[0-2])$') { return @{ ok = $false; reason = "month is not yyyy-mm: '$month'" } }
  $monthStart = [datetime]::ParseExact("$month-01", 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
  $monthEnd = $monthStart.AddMonths(1).AddDays(-1)

  $parsed = @{}
  foreach ($field in 'first_day', 'last_day') {
    $text = "$($row.$field)"
    $d = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($text, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::None, [ref]$d)) {
      return @{ ok = $false; reason = "$field is not a yyyy-mm-dd date: '$text'" }
    }
    if ($d -lt $monthStart -or $d -gt $monthEnd) {
      return @{ ok = $false; reason = "$field ($text) falls outside month $month" }
    }
    $parsed[$field] = $d
  }
  if ($parsed.first_day -gt $parsed.last_day) {
    return @{ ok = $false; reason = "first_day ($("$($row.first_day)")) is after last_day ($("$($row.last_day)"))" }
  }

  $countText = "$($row.trip_rows)"
  if ($countText -notmatch '^[0-9]+$') { return @{ ok = $false; reason = "trip_rows is not a positive integer: '$countText'" } }
  $count = [int64]0
  if (-not [int64]::TryParse($countText, [ref]$count)) { return @{ ok = $false; reason = "trip_rows does not fit a signed 64-bit integer: '$countText'" } }
  if ($count -le 0) { return @{ ok = $false; reason = "trip_rows must be positive: '$countText'" } }

  return @{ ok = $true; month = $month; firstDay = $parsed.first_day; lastDay = $parsed.last_day; trip_rows = $count }
}

# --- spend: one cap line, one reserve, one reservation per call ------------------------------
function Get-BudgetLine([string]$Phase) {
  # 'work' is everything before cleanup: the total minus the reserve. 'cleanup' is the reserve,
  # which only the drop and the witness proof may draw on.
  if ($Phase -eq 'cleanup') { return [int64]$script:BenchCleanupReserveMiB }
  if ($Phase -eq 'work') { return [int64]($script:BenchTotalMiB - $script:BenchCleanupReserveMiB) }
  throw "unknown budget phase '$Phase'"
}

function Test-Reservation {
  # A call reserves its guard fee plus its target cap before submission. It is allowed only if
  # that whole reservation fits the line it draws on after everything already committed there.
  param(
    [int64]$LineMiB,
    [int64]$CommittedMiB,
    [int64]$GuardMiB = $script:GuardFeeMiB,
    [int64]$TargetMiB
  )
  $reserved = [int64]($GuardMiB + $TargetMiB)
  $ok = ($GuardMiB -ge 0) -and ($TargetMiB -ge 0) -and
    (($CommittedMiB + $reserved) -le $LineMiB)
  return @{ ok = $ok; reserved = $reserved; remaining = [int64]($LineMiB - $CommittedMiB - $reserved) }
}

function Get-ProjectedCharge([int64]$CapMiB, $BilledMiB) {
  # A job whose billed bytes cannot be read is charged its full cap, never zero (D17).
  if ($null -eq $BilledMiB -or "$BilledMiB" -eq '') { return [int64]$CapMiB }
  return [int64]$BilledMiB
}

function ConvertTo-ProjectionBytes($Object) {
  # Returns @{ ok = $true; bytes } or @{ ok = $false; reason }. `bq show` metadata, not a query:
  # no cap, nothing billed. A missing, null, zero or non-numeric numBytes is unknown, never a
  # zero-cost copy (the same rule preflight uses for owned storage).
  if ($null -eq $Object) { return @{ ok = $false; reason = 'metadata is null' } }
  $prop = $Object.PSObject.Properties['numBytes']
  if ($null -eq $prop -or $null -eq $prop.Value) { return @{ ok = $false; reason = 'numBytes is missing or null' } }
  $raw = "$($prop.Value)"
  $n = [int64]0
  if ($raw -notmatch '^[0-9]+$' -or -not [int64]::TryParse($raw, [ref]$n)) {
    return @{ ok = $false; reason = "numBytes is not a non-negative integer: '$raw'" }
  }
  if ($n -le 0) { return @{ ok = $false; reason = "numBytes is $n; a table owns more than zero" } }
  return @{ ok = $true; bytes = $n }
}

# --- arms: pure parsers, so -SelfTest can prove every refusal offline ------------------------
function ConvertFrom-ArmDays($FirstDay, $LastDay, $TripRows) {
  # Returns @{ ok; month; firstDay; lastDay; days; tripRows } or @{ ok = $false; reason }.
  # Both days must be real dates in one month, ordered, spanning 1..31 days; the count positive.
  $parsed = @{}
  foreach ($pair in @(@('firstDay', $FirstDay), @('lastDay', $LastDay))) {
    $text = "$($pair[1])"
    $d = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($text, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::None, [ref]$d)) {
      return @{ ok = $false; reason = "$($pair[0]) is not a yyyy-MM-dd date: '$text'" }
    }
    $parsed[$pair[0]] = $d
  }
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $month = $parsed.firstDay.ToString('yyyy-MM', $inv)
  if ($month -notmatch '^[0-9]{4}-(0[1-9]|1[0-2])$') { return @{ ok = $false; reason = "month is not yyyy-MM: '$month'" } }
  if ($parsed.lastDay.ToString('yyyy-MM', $inv) -ne $month) {
    return @{ ok = $false; reason = "the days span two months: $($parsed.firstDay.ToString('yyyy-MM-dd'))..$($parsed.lastDay.ToString('yyyy-MM-dd'))" }
  }
  if ($parsed.firstDay -gt $parsed.lastDay) { return @{ ok = $false; reason = 'firstDay is after lastDay' } }
  $days = [int](($parsed.lastDay - $parsed.firstDay).Days + 1)
  if ($days -lt 1 -or $days -gt 31) { return @{ ok = $false; reason = "day span is $days, expected 1..31" } }
  $countText = "$TripRows"
  $count = [int64]0
  if ($countText -notmatch '^[0-9]+$' -or -not [int64]::TryParse($countText, [ref]$count) -or $count -le 0) {
    return @{ ok = $false; reason = "tripRows is not a positive integer: '$countText'" }
  }
  return @{ ok = $true; month = $month; firstDay = $parsed.firstDay; lastDay = $parsed.lastDay; days = $days; tripRows = $count }
}

function Get-DecimalParts([string]$Text) {
  # '00123.4500' -> @{ neg = $false; int = '123'; frac = '45' }; $null when it is not a decimal.
  $raw = "$Text".Trim()
  if ($raw -notmatch '^(-?)([0-9]+)(?:\.([0-9]+))?$') { return $null }
  $int = $Matches[2].TrimStart('0')
  if ($int -eq '') { $int = '0' }
  $frac = "$($Matches[3])".TrimEnd('0')
  $neg = ($Matches[1] -eq '-') -and -not ($int -eq '0' -and $frac -eq '')
  return @{ neg = $neg; int = $int; frac = $frac }
}

function Compare-DecimalText([string]$Left, [string]$Right) {
  # Exact decimal comparison, never a double: -1, 0, 1, or $null when either side is malformed.
  $a = Get-DecimalParts $Left
  $b = Get-DecimalParts $Right
  if ($null -eq $a -or $null -eq $b) { return $null }
  if ($a.neg -ne $b.neg) { if ($a.neg) { return -1 } else { return 1 } }
  $cmp = 0
  if ($a.int.Length -ne $b.int.Length) { $cmp = if ($a.int.Length -lt $b.int.Length) { -1 } else { 1 } }
  elseif ($a.int -cne $b.int) { $cmp = if ([string]::CompareOrdinal($a.int, $b.int) -lt 0) { -1 } else { 1 } }
  else {
    $len = [Math]::Max($a.frac.Length, $b.frac.Length)
    $af = $a.frac.PadRight($len, '0')
    $bf = $b.frac.PadRight($len, '0')
    if ($af -cne $bf) { $cmp = if ([string]::CompareOrdinal($af, $bf) -lt 0) { -1 } else { 1 } }
  }
  if ($a.neg) { return -$cmp }
  return $cmp
}

function ConvertFrom-ArmRows($Lines) {
  # One 'n,s' header and exactly one data row; the wrapper's guard and job lines are ignored.
  $text = @($Lines | ForEach-Object { "$_" })
  $heads = @($text | Where-Object { $_.Trim() -eq 'n,s' })
  if ($heads.Count -ne 1) { return @{ ok = $false; reason = "found $($heads.Count) 'n,s' header line(s), expected 1" } }
  $idx = [array]::IndexOf($text, $heads[0])
  if ($idx -ge ($text.Count - 1)) { return @{ ok = $false; reason = 'the result has no data row' } }
  $after = @($text[($idx + 1)..($text.Count - 1)] | Where-Object { $_.Trim() -ne '' })
  if ($after.Count -eq 0) { return @{ ok = $false; reason = 'the result has no data row' } }
  $cells = $after[0].Trim() -split ','
  if ($cells.Count -ne 2) { return @{ ok = $false; reason = "the result row has $($cells.Count) cell(s): '$($after[0].Trim())'" } }
  $n = [int64]0
  if ($cells[0] -notmatch '^[0-9]+$' -or -not [int64]::TryParse($cells[0], [ref]$n)) {
    return @{ ok = $false; reason = "n is not a non-negative integer: '$($cells[0])'" }
  }
  if ($null -eq (Get-DecimalParts $cells[1])) { return @{ ok = $false; reason = "s is not a decimal: '$($cells[1])'" } }
  $extra = @($after | Select-Object -Skip 1 | Where-Object { $_ -match '^[0-9]+,' })
  if ($extra.Count -gt 0) { return @{ ok = $false; reason = "the result has $($extra.Count + 1) data row(s), expected 1" } }
  return @{ ok = $true; n = $n; s = $cells[1].Trim() }
}

function Get-ReferenceTable($Raw) {
  # The plan calls this `referencedTable`; the job JSON field is `referencedTables`, whose entry is
  # either 'project:dataset.table' / 'project.dataset.table' or an object with projectId, datasetId
  # and tableId (bq show -j uses the object form). Anything else returns $null.
  if ($null -eq $Raw) { return $null }
  if ($Raw -is [string]) {
    $text = $Raw.Trim()
    if ($text -match '^([^:.]+)[.:]([^.]+)\.([^.]+)$') {
      return "$($Matches[1]).$($Matches[2]).$($Matches[3])"
    }
    return $null
  }
  $props = @{}
  if ($Raw -is [System.Collections.IDictionary]) {
    foreach ($k in $Raw.Keys) { $props["$k".ToLowerInvariant()] = "$($Raw[$k])" }
  } else {
    foreach ($p in $Raw.PSObject.Properties) { $props[$p.Name.ToLowerInvariant()] = "$($p.Value)" }
  }
  foreach ($key in 'projectid', 'datasetid', 'tableid') {
    if (-not $props.ContainsKey($key) -or $props[$key].Trim() -eq '') { return $null }
  }
  return "$($props['projectid']).$($props['datasetid']).$($props['tableid'])"
}

function Get-SliceCommittedMiB([string]$LogPath) {
  # What the slice has already spent, read from the ledger: from the first `sql/bench/` row's
  # timestamp onward, sum billed bytes, or the cap when billing did not read (D17). Rounded up.
  if (-not (Test-Path $LogPath)) { return @{ ok = $false; reason = "no ledger at $LogPath" } }
  $rows = @()
  foreach ($line in (Get-Content $LogPath)) {
    if ("$line".Trim() -eq '') { continue }
    $cells = "$line" -split ','
    if ($cells.Count -ne 8) { return @{ ok = $false; reason = "the ledger has a line with $($cells.Count) cells, expected 8: '$line'" } }
    $rows += ,$cells
  }
  $startIndex = -1
  for ($i = 0; $i -lt $rows.Count; $i++) {
    $row = $rows[$i]
    if ($row[0] -eq 'ts') { continue }
    $file = ($row[1] -replace '\\', '/').ToLowerInvariant()
    if ($file -like 'sql/bench/*') { $startIndex = $i; break }
  }
  if ($startIndex -lt 0) { return @{ ok = $false; reason = 'no sql/bench/ row in the ledger, so the slice has no start' } }
  # The guard for the first bench call is billed just before it; include that one row, not more.
  if ($startIndex -gt 0 -and "$($rows[$startIndex - 1][1])".Trim() -ieq 'guard:information_schema') {
    $startIndex--
  }
  $start = $rows[$startIndex]
  $startTs = [datetimeoffset]::MinValue
  if (-not [datetimeoffset]::TryParse($start[0], [Globalization.CultureInfo]::InvariantCulture,
      [Globalization.DateTimeStyles]::None, [ref]$startTs)) {
    return @{ ok = $false; reason = "the first bench row has no parseable ts: '$($start[0])'" }
  }
  [int64]$bytes = 0
  foreach ($row in $rows) {
    if ($row[0] -eq 'ts') { continue }
    $ts = [datetimeoffset]::MinValue
    if (-not [datetimeoffset]::TryParse($row[0], [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::None, [ref]$ts)) {
      return @{ ok = $false; reason = "a ledger row has no parseable ts: '$($row[0])'" }
    }
    if ($ts -lt $startTs) { continue }
    $billed = "$($row[4])".Trim()
    $cap = "$($row[6])".Trim()
    if ($billed -match '^[0-9]+$') { $bytes += [int64]$billed }
    elseif ($cap -match '^[0-9]+$') { $bytes += [int64]$cap }
    else { return @{ ok = $false; reason = "job $($row[2]) has neither billed nor cap bytes" } }
  }
  return @{ ok = $true; mib = [int64][Math]::Ceiling([double]$bytes / 1MB); bytes = $bytes }
}

function Read-MetaInt($Value, [string]$Label) {
  $raw = "$Value"
  $n = [int64]0
  if ($raw -eq '' -or $raw -notmatch '^[0-9]+$' -or -not [int64]::TryParse($raw, [ref]$n)) { return $null }
  return $n
}

function ConvertFrom-ArmMetadata($Object, [string]$ExpectedTable, [int64]$CapBytes, [int]$SpanDays = 0, $LessThanBytes = $null) {
  # Typed job metadata. Returns @{ ok; processed; billed; slots; partitions } or a refusal.
  if ($null -eq $Object) { return @{ ok = $false; reason = 'job metadata is null' } }
  $q = $Object.configuration.query
  if ($null -eq $q) { return @{ ok = $false; reason = 'configuration.query is missing' } }
  $cache = $q.PSObject.Properties['useQueryCache']
  if ($null -eq $cache) { return @{ ok = $false; reason = 'useQueryCache is absent (the default is true)' } }
  if ($cache.Value -isnot [bool] -or $cache.Value -ne $false) {
    return @{ ok = $false; reason = "useQueryCache is '$($cache.Value)', expected false" }
  }
  $cap = Read-MetaInt $q.maximumBytesBilled 'maximumBytesBilled'
  if ($null -eq $cap -or $cap -ne $CapBytes) {
    return @{ ok = $false; reason = "maximumBytesBilled is '$($q.maximumBytesBilled)', expected $CapBytes" }
  }
  # The plan calls this `referencedTable`; the job JSON field holding it is `referencedTables`.
  $tables = @($Object.statistics.query.referencedTables)
  if ($tables.Count -ne 1) {
    return @{ ok = $false; reason = "referencedTables has $($tables.Count) entry(ies), expected 1" }
  }
  $seen = Get-ReferenceTable $tables[0]
  if ($null -eq $seen) {
    return @{ ok = $false; reason = "referencedTables entry is not a table reference: '$($tables[0])'" }
  }
  if ($seen -ne $ExpectedTable) { return @{ ok = $false; reason = "referenced table is '$seen', expected '$ExpectedTable'" } }
  $processed = Read-MetaInt $Object.statistics.query.totalBytesProcessed 'totalBytesProcessed'
  if ($null -eq $processed) {
    return @{ ok = $false; reason = "totalBytesProcessed is not an integer: '$($Object.statistics.query.totalBytesProcessed)'" }
  }
  $billed = Read-MetaInt $Object.statistics.query.totalBytesBilled 'totalBytesBilled'
  if ($null -eq $billed) {
    return @{ ok = $false; reason = "totalBytesBilled is not an integer: '$($Object.statistics.query.totalBytesBilled)'" }
  }
  $slots = Read-MetaInt $Object.statistics.query.totalSlotMs 'totalSlotMs'
  if ($null -eq $slots) {
    return @{ ok = $false; reason = "totalSlotMs is not an integer: '$($Object.statistics.query.totalSlotMs)'" }
  }
  $partitions = Read-MetaInt $Object.statistics.query.totalPartitionsProcessed 'totalPartitionsProcessed'
  if ($SpanDays -gt 0) {
    if ($null -eq $partitions) {
      return @{ ok = $false; reason = "totalPartitionsProcessed is not an integer: '$($Object.statistics.query.totalPartitionsProcessed)'" }
    }
    if ($partitions -le 0) { return @{ ok = $false; reason = "totalPartitionsProcessed is $partitions, expected positive" } }
    if ($partitions -gt $SpanDays) { return @{ ok = $false; reason = "totalPartitionsProcessed is $partitions, larger than the $SpanDays-day span" } }
  }
  if ($null -ne $LessThanBytes -and $processed -ge [int64]$LessThanBytes) {
    return @{ ok = $false; reason = "totalBytesProcessed $processed is not below arm A's $LessThanBytes" }
  }
  return @{ ok = $true; processed = $processed; billed = $billed; slots = $slots; partitions = $partitions }
}

function Get-LedgerRowForJob($Lines, [string]$JobId) {
  # The ledger row is the record of what this job ran and its sha256; exactly one row must match.
  $hits = @()
  foreach ($line in @($Lines)) {
    $cells = "$line" -split ','
    if ($cells.Count -ne 8) { continue }
    if ($cells[2] -eq $JobId) { $hits += ,$cells }
  }
  if ($hits.Count -ne 1) { return @{ ok = $false; reason = "the ledger has $($hits.Count) row(s) for job $JobId, expected 1" } }
  $row = $hits[0]
  if ($row[7] -notmatch '^[0-9a-f]{64}$') {
    return @{ ok = $false; reason = "the ledger sha256 for $JobId is not 64 lowercase hex: '$($row[7])'" }
  }
  return @{ ok = $true; file = $row[1]; sha256 = $row[7]; billed = $row[4]; cap = $row[6] }
}

function Test-SelectionJob($Object, [string]$JobId, [int64]$CapBytes, [string]$LedgerSha) {
  # The selection job must carry the recorded cap and the provenance stamp matching its ledger row.
  if ($null -eq $Object) { return @{ ok = $false; reason = 'selection job metadata is null' } }
  $cfg = $Object.configuration.query
  if ($null -eq $cfg) { return @{ ok = $false; reason = 'the selection job has no configuration.query' } }
  $capText = "$($cfg.maximumBytesBilled)"
  $cap = [int64]0
  if ($capText -notmatch '^[0-9]+$' -or -not [int64]::TryParse($capText, [ref]$cap) -or $cap -ne $CapBytes) {
    return @{ ok = $false; reason = "selection maximumBytesBilled is '$capText', expected $CapBytes" }
  }
  $stamp = "-- fleetiq-file:sql/bench/select_month.sql sha256:$LedgerSha"
  if ("$($cfg.query)" -notlike "*$stamp*") {
    return @{ ok = $false; reason = "the selection query text does not carry '$stamp'" }
  }
  if ("$($Object.jobReference.jobId)" -ne $JobId) {
    return @{ ok = $false; reason = "the job metadata names '$($Object.jobReference.jobId)', expected '$JobId'" }
  }
  return @{ ok = $true }
}

function Get-ArmSql([string]$Table, [string]$FirstDay, [string]$LastDay) {
  # One predicate, rendered into whichever table the arm reads.
  $sql = @'
SELECT COUNT(*) AS n, SUM(gross_fare) AS s
FROM `TABLE`
WHERE service_date BETWEEN DATE 'FIRST' AND DATE 'LAST'
'@
  return $sql.Replace('TABLE', $Table).Replace('FIRST', $FirstDay).Replace('LAST', $LastDay)
}

function Format-SelectionLine([string]$Month, [int64]$TripRows, [datetime]$FirstDay, [datetime]$LastDay, [string]$JobId) {
  # tasks/plan-m02b.md: `selection <yyyy-mm> <n> rows <first>..<last> job=<id> OK`.
  return ("selection {0} {1} rows {2}..{3} job={4} OK" -f `
      $Month, $TripRows, $FirstDay.ToString('yyyy-MM-dd'), $LastDay.ToString('yyyy-MM-dd'), $JobId)
}

function Format-ArmsAgreeLine([int64]$Rows, [string]$SumText) {
  # tasks/plan-m02b.md: `arms agree rows=<n> fare=<sum> OK`; the sum stays the decimal text.
  return ("arms agree rows={0} fare={1} OK" -f $Rows, $SumText)
}

function Format-PruningLine([int64]$Partitions, [int]$Days) {
  # tasks/plan-m02b.md: `pruning partitions=<k> <= <days> OK, bytes < arm A OK`.
  return ("pruning partitions={0} <= {1} OK, bytes < arm A OK" -f $Partitions, $Days)
}

function ConvertFrom-SelectionCsv($Lines) {
  # One 'month,first_day,last_day,trip_rows' header and one data row, then the pure row decision.
  $text = @($Lines | ForEach-Object { "$_" })
  $heads = @($text | Where-Object { $_.Trim() -eq 'month,first_day,last_day,trip_rows' })
  if ($heads.Count -ne 1) { return @{ ok = $false; reason = "found $($heads.Count) selection header line(s), expected 1" } }
  $idx = [array]::IndexOf($text, $heads[0])
  $after = @($text[($idx + 1)..($text.Count - 1)] | Where-Object { $_.Trim() -ne '' })
  if ($after.Count -eq 0) { return @{ ok = $false; reason = 'the selection has no data row' } }
  $cells = $after[0].Trim() -split ','
  if ($cells.Count -ne 4) { return @{ ok = $false; reason = "the selection row has $($cells.Count) cell(s): '$($after[0].Trim())'" } }
  $extra = @($after | Select-Object -Skip 1 | Where-Object { ($_ -split ',').Count -eq 4 })
  if ($extra.Count -gt 0) { return @{ ok = $false; reason = "the selection has $($extra.Count + 1) data row(s), expected 1" } }
  return ConvertFrom-SelectionRows @([pscustomobject]@{
      month = $cells[0]; first_day = $cells[1]; last_day = $cells[2]; trip_rows = $cells[3]
    })
}

function Get-RefusalVerdict([int]$ExitCode, [string]$JobId, [string]$JobText, [int64]$CapBytes = 1048576) {
  # Three facts together: exit 1, the cap read back from `bq show -j`, and the cap-refusal text in
  # that same job. A guard refusal (exit 2, no job id) is not a proof.
  if ($ExitCode -ne 1) {
    $hint = if ($ExitCode -eq 2) { ' (a guard refusal, not a cap refusal)' } else { '' }
    return @{ ok = $false; reason = "the refusal probe exited $ExitCode, expected 1$hint" }
  }
  if ("$JobId" -notmatch '^fleetiq_[A-Za-z0-9_]+$') { return @{ ok = $false; reason = 'the refusal probe printed no job id' } }
  $capText = $null
  try { $capText = "$((ConvertFrom-Json $JobText).configuration.query.maximumBytesBilled)" } catch {
    return @{ ok = $false; reason = 'the refusal job metadata is not JSON' }
  }
  if ($capText -ne "$CapBytes") {
    return @{ ok = $false; reason = "the refusal job maximumBytesBilled is '$capText', expected $CapBytes" }
  }
  $message = "Query exceeded limit for bytes billed: $CapBytes"
  if ("$JobText" -notlike "*$message*") {
    return @{ ok = $false; reason = "the refusal job does not carry '$message'" }
  }
  return @{ ok = $true }
}

function Get-WitnessVerdict($Lines) {
  # Exactly one `scratch=0 witnesses=2` row; a bare zero cannot tell a drop from a blind view.
  $text = @($Lines | ForEach-Object { "$_" })
  $hits = @($text | Where-Object { $_.Trim() -match '^scratch=[0-9]+ witnesses=[0-9]+$' })
  if ($hits.Count -ne 1) { return @{ ok = $false; reason = "found $($hits.Count) witness row(s), expected 1" } }
  $row = $hits[0].Trim()
  if ($row -ne 'scratch=0 witnesses=2') { return @{ ok = $false; reason = "the witness row is '$row', expected 'scratch=0 witnesses=2'" } }
  return @{ ok = $true; text = $row }
}

function Test-NotFoundText([int]$ExitCode, [string]$Text) {
  # `bq show` here wraps the name and prints no location clause, so collapse whitespace first and
  # let the table identity be the proof. A wrapped name can land on `fleetiq- analytics`; rejoin a
  # hyphen split before matching. Exit 2 corroborates only, as the plan says.
  $expected = 'Not found: Table fleetiq-analytics-2026:bench.zone_daily_unpartitioned'
  $flat = ("$Text" -replace '\s+', ' ').Trim()
  $flat = $flat -replace '(?<=[A-Za-z0-9])- (?=[A-Za-z0-9])', '-'
  $ok = $flat.Contains($expected)
  $reason = ''
  if ($flat -match 'Access Denied') {
    $ok = $false
    $reason = 'the text is an Access Denied error'
  } elseif (-not $ok) {
    $reason = "the text does not carry '$expected'"
  } elseif ($flat -match 'was not found in location ([A-Za-z0-9_-]+)' -and $Matches[1] -ne 'US') {
    $ok = $false
    $reason = "the location clause names '$($Matches[1])', expected US"
  }
  return @{ ok = $ok; expected = $expected; exit = $ExitCode; reason = $reason }
}

function Get-SpendVerdict([int64]$TotalMiB, [string[]]$Unverified = @()) {
  # PASS only when every number read and the slice total is within the allowance.
  $missing = @($Unverified | Where-Object { "$_" -ne '' })
  if ($missing.Count -gt 0) {
    return @{ ok = $false; reason = "billed bytes did not read for $($missing.Count) job(s): $($missing -join ', ')" }
  }
  if ($TotalMiB -gt $script:BenchTotalMiB) {
    return @{ ok = $false; reason = "spend $TotalMiB MiB exceeds $($script:BenchTotalMiB) MiB" }
  }
  return @{ ok = $true }
}

function Test-ParameterCollisions([string]$Path, [string[]]$ParameterNames) {
  # PowerShell names are case-insensitive: assigning $arms silently retypes [switch]$Arms (the
  # 2026-12-04 -Arms abort). Refuse any assignment whose target equals a declared parameter.
  $tokens = $null
  $parseErrors = $null
  $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$parseErrors)
  if ($null -eq $ast) { return @{ ok = $false; hits = @('the script could not be parsed') } }
  $declared = @{}
  foreach ($name in $ParameterNames) { $declared[$name.ToLowerInvariant()] = $name }
  $hits = @()
  $assignments = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)
  foreach ($node in $assignments) {
    $left = $node.Left
    if ($left -is [System.Management.Automation.Language.VariableExpressionAst]) {
      $name = $left.VariablePath.UserPath
      if ($declared.ContainsKey($name.ToLowerInvariant())) {
        $hits += "$name at line $($node.Extent.StartLineNumber)"
      }
    }
  }
  return @{ ok = ($hits.Count -eq 0); hits = $hits }
}

$modes = @(@($SelfTest, $Twin, $Arms, $Attack, $Run) | Where-Object { $_ })
if ($modes.Count -gt 1) {
  Write-Host 'REFUSED: -SelfTest, -Twin, -Arms, -Attack and -Run are separate modes; pick one' -ForegroundColor Red
  exit 2
}

if (-not $SelfTest -and -not $Twin -and -not $Arms -and -not $Attack -and -not $Run) {
  Write-Host 'usage: bench.ps1 -SelfTest | -Twin | -Arms -SelectJob <id> -FirstDay <yyyy-MM-dd> -LastDay <yyyy-MM-dd> -TripRows <n> | -Attack | -Run' -ForegroundColor Red
  Write-Host '  -Run is the whole live slice (selection, twin, arms, refusal, drop, witness, spend). It runs only when you pass -Run.' -ForegroundColor Red
  exit 2
}

# --- twin build (B2): shared by -Twin and -Run ------------------------------------------------
function Invoke-TwinBuild {
  $script:Root = Split-Path -Parent $PSScriptRoot
  $script:Project = 'fleetiq-analytics-2026'
  $script:Gold = 'gold.zone_daily'
  $script:TwinTable = 'bench.zone_daily_unpartitioned'
  $script:BoundBytes = [int64]8GB
  $script:HeadroomBytes = [int64]512MB
  $script:CopyCap = [int64]268435456
  $script:Inv = [Globalization.CultureInfo]::InvariantCulture

  function Format-Number([int64]$Value) { [string]::Format($script:Inv, '{0:N0}', $Value) }
  function Format-Iso([int64]$Ms) { [DateTimeOffset]::FromUnixTimeMilliseconds($Ms).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') }
  function Get-Excerpt([string]$Text, [int]$Length = 300) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return '(no output)' }
    $flat = ($Text -replace '\s+', ' ').Trim()
    if ($flat.Length -le $Length) { return $flat }
    return $flat.Substring(0, $Length) + '...'
  }
  function Stop-Bench([string]$Reason) {
    # Throws, so -Run's cleanup path can drop the twin on any failure. The wrappers turn it into
    # exit 2 with the same message.
    throw $Reason
  }
  function Invoke-BqMeta([string[]]$Arguments) {
    $code = -1
    $text = ''
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
      $text = (& bq @Arguments 2>&1 | ForEach-Object { "$_" }) -join [Environment]::NewLine
      $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $prev }
    [pscustomobject]@{ Command = ('bq ' + ($Arguments -join ' ')); ExitCode = $code; Text = $text }
  }
  function ConvertTo-Int64([string]$Raw, [string]$Label) {
    # Grouped digits only, invariant: 185,528,122. A malformed count refuses rather than rounds.
    $digits = $Raw -replace ',', ''
    $n = [int64]0
    if ($Raw -notmatch '^[0-9]{1,3}(,[0-9]{3})*$' -or -not [int64]::TryParse($digits, [ref]$n)) {
      Stop-Bench "$Label is not a grouped non-negative integer: '$Raw'"
    }
    return $n
  }
  function Read-TypedInt($Object, [string]$Property, [string]$Label) {
    $raw = "$($Object.$Property)"
    $n = [int64]0
    if ($raw -eq '' -or $raw -notmatch '^[0-9]+$' -or -not [int64]::TryParse($raw, [ref]$n)) {
      Stop-Bench "$Label $Property is not a non-negative integer: '$raw'"
    }
    return $n
  }
  function Get-SchemaShape($Object, [string]$Label) {
    $fields = @($Object.schema.fields)
    if ($fields.Count -eq 0) { Stop-Bench "$Label schema is missing or empty" }
    return @($fields | ForEach-Object { "$($_.name)|$($_.type)|$($_.mode)" })
  }
  function Invoke-PreflightInventory([string]$When) {
    $pf = Join-Path $PSScriptRoot 'preflight.ps1'
    $lines = @(& $pf 6>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    Write-Host ''
    Write-Host "preflight $When (exit $code):"
    foreach ($line in $lines) { Write-Host "  $line" }
    if ($code -ne 0) { Stop-Bench "preflight $When refused (exit $code); no CTAS was submitted" }
    $owned = $null
    foreach ($line in $lines) {
      $m = [regex]::Match($line, 'owned total: ([0-9]{1,3}(?:,[0-9]{3})*) B')
      if ($m.Success) { $owned = ConvertTo-Int64 $m.Groups[1].Value "preflight $When owned total" }
    }
    if ($null -eq $owned) { Stop-Bench "preflight $When printed no readable owned total" }
    return [pscustomobject]@{ Code = $code; Owned = [int64]$owned; Lines = $lines }
  }
  function Invoke-TwinProjection {
    # The twin copies every row, so its projection is gold's logical bytes: the same numBytes
    # preflight reads. This is `bq show` metadata, not a query - no cap, nothing billed, so the
    # spend table starts at the twin build. INFORMATION_SCHEMA.TABLE_STORAGE read Access Denied
    # on this project (2026-12-04), and its 32 MiB-capped query was removed with it.
    $show = Invoke-BqMeta @('show', '--format=json', "--project_id=$($script:Project)", $script:Gold)
    if ($show.ExitCode -ne 0) {
      Stop-Bench "bq show $($script:Gold) exited $($show.ExitCode), so the projected twin is unknown: $(Get-Excerpt $show.Text)"
    }
    $obj = $null
    try { $obj = ConvertFrom-Json $show.Text } catch { Stop-Bench "gold metadata is not JSON: $(Get-Excerpt $show.Text)" }
    $parsed = ConvertTo-ProjectionBytes $obj
    if (-not $parsed.ok) { Stop-Bench "gold numBytes refused: $($parsed.reason)" }
    $n = [int64]$parsed.bytes
    Write-Host ("projected twin: {0} B from {1}" -f (Format-Number $n), $show.Command)
    return $n
  }

    if (-not (Get-Command bq -ErrorAction SilentlyContinue)) { Stop-Bench 'bq is not on PATH' }
    $bq = Join-Path $PSScriptRoot 'bq.ps1'
    $copyPath = Join-Path $script:Root 'sql/bench/bench_copy.sql'
    if (-not (Test-Path $copyPath)) { Stop-Bench 'no such file: sql/bench/bench_copy.sql' }

    # a. Admission, before any CTAS.
    Write-Host 'admission - fresh inventory, projected twin, 0.5 GiB headroom'
    $pre = Invoke-PreflightInventory 'before the build'
    $projected = Invoke-TwinProjection
    $sum = [int64]($pre.Owned + $projected + $script:HeadroomBytes)
    Write-Host ("admission owned={0} B projected={1} B headroom={2} B sum={3} B <= {4} B" -f `
        (Format-Number $pre.Owned), (Format-Number $projected), (Format-Number $script:HeadroomBytes), `
        (Format-Number $sum), (Format-Number $script:BoundBytes))
    if ($sum -gt $script:BoundBytes) {
      Stop-Bench ("owned {0} B + twin {1} B + 0.5 GiB = {2} B, past the {3} B (8 GiB) bound" -f `
          (Format-Number $pre.Owned), (Format-Number $projected), (Format-Number $sum), (Format-Number $script:BoundBytes))
    }
    Write-Host ("admission owned={0} B twin<={1} B OK" -f (Format-Number $pre.Owned), (Format-Number $projected))

    # The twin must not already exist; this mode never drops one.
    $existing = Invoke-BqMeta @('show', '--format=json', "--project_id=$($script:Project)", $script:TwinTable)
    if ($existing.ExitCode -eq 0) {
      Stop-Bench "$($script:TwinTable) already exists; this mode does not drop it. Clear it yourself"
    }
    if ($existing.Text -notmatch 'Not found: Table' -or $existing.Text -notmatch 'zone_daily_unpartitioned') {
      Stop-Bench ("cannot tell whether {0} exists (bq show exited {1}): {2}" -f `
          $script:TwinTable, $existing.ExitCode, (Get-Excerpt $existing.Text))
    }
    Write-Host "twin absent: $($existing.Command) -> Not found OK"

    # b. The twin: plain CREATE TABLE, fixed file, 256 MiB cap.
    Write-Host ("twin build: bq.ps1 run sql/bench/bench_copy.sql -MaxBytes {0}" -f $script:CopyCap)
    $buildLines = @(& $bq run $copyPath -MaxBytes $script:CopyCap 6>&1 | ForEach-Object { "$_" })
    $buildCode = $LASTEXITCODE
    foreach ($line in $buildLines) { Write-Host "  $line" }
    $jobId = ''
    foreach ($line in $buildLines) {
      $m = [regex]::Match($line, 'job (fleetiq_[A-Za-z0-9_]+) (ok|FAILED)')
      if ($m.Success) { $jobId = $m.Groups[1].Value }
    }
    $ownedFlag = $false
    if ($jobId) {
      $job = Invoke-BqMeta @('show', '--format=json', "--project_id=$($script:Project)", '-j', $jobId)
      $state = ''
      if ($job.ExitCode -eq 0) { try { $state = "$((ConvertFrom-Json $job.Text).status.state)" } catch { $state = '' } }
      $table = Invoke-BqMeta @('show', '--format=json', "--project_id=$($script:Project)", $script:TwinTable)
      if ($buildCode -eq 0 -and $state -eq 'DONE' -and $table.ExitCode -eq 0) {
        $ownedFlag = $true
        # From this point the table is ours; -Run's cleanup drops it on every later path.
        $script:TwinOwned = $true
        Write-Host "twin ownership: owned - job $jobId DONE and bq show returns the table"
      } else {
        Write-Host ("twin ownership: unproven - build exit {0}, job state '{1}', table show exit {2}; nothing will be dropped" -f `
            $buildCode, $state, $table.ExitCode) -ForegroundColor Yellow
      }
    } else {
      Write-Host ("twin ownership: unproven - build exit {0} printed no job id; nothing will be dropped" -f $buildCode) -ForegroundColor Yellow
    }
    if (-not $ownedFlag) { Stop-Bench 'the twin build did not report success, so no assertion can trust the table' }
    Write-Host "twin build job $jobId OK"

    # c. Typed assertions on both tables, each read by its own bq show.
    $goldShow = Invoke-BqMeta @('show', '--format=json', "--project_id=$($script:Project)", $script:Gold)
    $twinShow = Invoke-BqMeta @('show', '--format=json', "--project_id=$($script:Project)", $script:TwinTable)
    if ($goldShow.ExitCode -ne 0) { Stop-Bench "bq show $($script:Gold) exited $($goldShow.ExitCode)" }
    if ($twinShow.ExitCode -ne 0) { Stop-Bench "bq show $($script:TwinTable) exited $($twinShow.ExitCode)" }
    $goldObj = $null
    $twinObj = $null
    try { $goldObj = ConvertFrom-Json $goldShow.Text } catch { Stop-Bench 'gold metadata is not JSON' }
    try { $twinObj = ConvertFrom-Json $twinShow.Text } catch { Stop-Bench 'twin metadata is not JSON' }
    Write-Host "metadata read from: $($goldShow.Command)"
    Write-Host "metadata read from: $($twinShow.Command)"

    $goldRows = Read-TypedInt $goldObj 'numRows' 'gold'
    $twinRows = Read-TypedInt $twinObj 'numRows' 'twin'
    if ($goldRows -ne $twinRows) { Stop-Bench "twin numRows $twinRows != gold numRows $goldRows" }
    Write-Host ("twin rows gold={0} twin={1} OK" -f (Format-Number $goldRows), (Format-Number $twinRows))

    $goldSchema = @(Get-SchemaShape $goldObj 'gold')
    $twinSchema = @(Get-SchemaShape $twinObj 'twin')
    if ($goldSchema.Count -ne $twinSchema.Count) {
      Stop-Bench "twin schema has $($twinSchema.Count) fields, gold has $($goldSchema.Count)"
    }
    for ($i = 0; $i -lt $goldSchema.Count; $i++) {
      if ($goldSchema[$i] -ne $twinSchema[$i]) {
        Stop-Bench "schema field $($i + 1) differs: gold '$($goldSchema[$i])', twin '$($twinSchema[$i])'"
      }
    }
    Write-Host ("twin schema {0} fields equal (name,type,mode,order) OK" -f $goldSchema.Count)

    $goldType = "$($goldObj.type)".ToUpperInvariant()
    $twinType = "$($twinObj.type)".ToUpperInvariant()
    if ($twinType -ne 'TABLE') { Stop-Bench "twin type is '$twinType', expected TABLE" }
    Write-Host ("twin type={0} OK (gold {1})" -f $twinType, $goldType)

    $twinTp = $twinObj.PSObject.Properties['timePartitioning']
    if ($null -ne $twinTp -and $null -ne $twinTp.Value) {
      Stop-Bench "twin carries timePartitioning: $(ConvertTo-Json $twinTp.Value -Compress -Depth 4)"
    }
    $goldTp = if ($null -ne $goldObj.PSObject.Properties['timePartitioning']) { $goldObj.timePartitioning } else { $null }
    $goldTpText = if ($null -eq $goldTp) { 'none' } else { "$($goldTp.type) on $($goldTp.field)" }
    Write-Host ("twin timePartitioning absent OK (gold {0})" -f $goldTpText)
    $twinRp = $twinObj.PSObject.Properties['rangePartitioning']
    if ($null -ne $twinRp -and $null -ne $twinRp.Value) {
      Stop-Bench "twin carries rangePartitioning: $(ConvertTo-Json $twinRp.Value -Compress -Depth 4)"
    }
    Write-Host 'twin rangePartitioning absent OK'

    $expMs = Read-TypedInt $twinObj 'expirationTime' 'twin'
    $targetMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() + (3 * 60 * 60 * 1000)
    $deltaMin = [Math]::Round(($expMs - $targetMs) / 60000.0, 1)
    if ([Math]::Abs($expMs - $targetMs) -gt 600000) {
      Stop-Bench ("twin expiration {0} is {1} min from +3h; expected about three hours" -f (Format-Iso $expMs), $deltaMin)
    }
    Write-Host ("twin exp={0} (+3h {1}, delta {2} min) OK" -f (Format-Iso $expMs), (Format-Iso $targetMs), $deltaMin)
    Write-Host ("twin {0} rows schema matches unpartitioned exp={1} OK" -f (Format-Number $twinRows), (Format-Iso $expMs))

    # d. Post-build preflight: the twin must now appear in owned storage.
    $post = Invoke-PreflightInventory 'after the build'
    $twinBytes = $null
    foreach ($line in $post.Lines) {
      $m = [regex]::Match($line, 'bench\.zone_daily_unpartitioned -> TABLE numBytes ([0-9]{1,3}(?:,[0-9]{3})*) B')
      if ($m.Success) { $twinBytes = ConvertTo-Int64 $m.Groups[1].Value 'post-build twin numBytes' }
    }
    if ($null -eq $twinBytes) { Stop-Bench "post-build preflight did not list $($script:TwinTable) as a TABLE with numeric numBytes" }
    Write-Host ("post-build owned={0} B, twin present numBytes={1} B OK" -f (Format-Number $post.Owned), (Format-Number ([int64]$twinBytes)))

    return [pscustomobject]@{
      ExpMs = [int64]$expMs; Rows = [int64]$twinRows; Bytes = [int64]$twinBytes; JobId = $jobId
    }
}

if ($Twin) {
  try {
    Invoke-TwinBuild | Out-Null
    Write-Host 'bench twin OK'
    exit 0
  } catch {
    Write-Host "REFUSED: bench -Twin stopped: $($_.Exception.Message)" -ForegroundColor Red
    exit 2
  }
}

# --- arms run (B3): shared by -Arms and -Run ---------------------------------------------------
function Invoke-ArmsRun($Span, [string]$SelectJob) {
  $script:ArmsRoot = Split-Path -Parent $PSScriptRoot
  $script:ArmsProject = 'fleetiq-analytics-2026'
  $script:ArmsTwin = "$($script:ArmsProject).bench.zone_daily_unpartitioned"
  $script:ArmsGold = "$($script:ArmsProject).gold.zone_daily"
  $script:ArmsCapBytes = [int64]134217728
  $script:ArmsCapMiB = [int64]128
  $script:ArmsSelectCapBytes = [int64]33554432
  # Prior spend is read from the ledger, never a constant: arm A's 30 MiB (job
  # fleetiq_20261204_040923_bc179c) and its guard are already there, so a rerun counts them.
  $script:ArmsInv = [Globalization.CultureInfo]::InvariantCulture

  function Stop-Arms([string]$Reason) {
    throw $Reason
  }
  function Format-ArmsNumber([int64]$Value) { [string]::Format($script:ArmsInv, '{0:N0}', $Value) }
  function Format-ArmsIso([int64]$Ms) { [DateTimeOffset]::FromUnixTimeMilliseconds($Ms).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') }
  function Invoke-ArmsBq([string[]]$Arguments) {
    $code = -1
    $text = ''
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
      $text = (& bq @Arguments 2>&1 | ForEach-Object { "$_" }) -join [Environment]::NewLine
      $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $prev }
    [pscustomobject]@{ Command = ('bq ' + ($Arguments -join ' ')); ExitCode = $code; Text = $text }
  }
  function Read-ArmsMib($Bytes) {
    # Budget is kept in MiB: billed bytes round up, and an unreadable count is the cap.
    if ($null -eq $Bytes -or "$Bytes" -eq '') { return $null }
    return [int64][Math]::Ceiling([double]$Bytes / 1MB)
  }

  $span = $Span
  if ($SelectJob -notmatch '^fleetiq_[A-Za-z0-9_]+$') { Stop-Arms "SelectJob is not a job id: '$SelectJob'" }

  # a. Free metadata: the selection is the record, and its ledger hash must match its own query text.
  $ledgerPath = Join-Path $script:ArmsRoot 'docs/costs/run-log.csv'
  if (-not (Test-Path $ledgerPath)) { Stop-Arms "no ledger at $ledgerPath" }
  $ledger = Get-LedgerRowForJob (Get-Content $ledgerPath) $SelectJob
  if (-not $ledger.ok) { Stop-Arms "selection ledger: $($ledger.reason)" }
  if ($ledger.file -ne 'sql/bench/select_month.sql') {
    Stop-Arms "the ledger row for $SelectJob ran '$($ledger.file)', not sql/bench/select_month.sql"
  }
  $selShow = Invoke-ArmsBq @('show', '--format=json', "--project_id=$($script:ArmsProject)", '-j', $SelectJob)
  if ($selShow.ExitCode -ne 0) {
    Stop-Arms "bq show -j $SelectJob exited $($selShow.ExitCode); the selection is unproven"
  }
  $selObj = $null
  try { $selObj = ConvertFrom-Json $selShow.Text } catch { Stop-Arms 'selection job metadata is not JSON' }
  $sel = Test-SelectionJob $selObj $SelectJob $script:ArmsSelectCapBytes $ledger.sha256
  if (-not $sel.ok) { Stop-Arms "selection job: $($sel.reason)" }
  Write-Host (Format-SelectionLine $span.month $span.tripRows $span.firstDay $span.lastDay $SelectJob)

  # The twin is a live dependency; an absent or expired one refuses before any job is submitted.
  $twinShow = Invoke-ArmsBq @('show', '--format=json', "--project_id=$($script:ArmsProject)", 'bench.zone_daily_unpartitioned')
  if ($twinShow.ExitCode -ne 0) {
    Stop-Arms "the twin is absent (bq show exited $($twinShow.ExitCode)); run -Twin first"
  }
  $twinObj = $null
  try { $twinObj = ConvertFrom-Json $twinShow.Text } catch { Stop-Arms 'twin metadata is not JSON' }
  $expRaw = "$($twinObj.expirationTime)"
  $expMs = [int64]0
  if ($expRaw -notmatch '^[0-9]+$' -or -not [int64]::TryParse($expRaw, [ref]$expMs)) {
    Stop-Arms "the twin has no readable expirationTime: '$expRaw'"
  }
  if ($expMs -le [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) {
    Stop-Arms "the twin expired at $(Format-ArmsIso $expMs); rebuild it with -Twin"
  }
  Write-Host ("twin {0} present, expires {1}" -f $script:ArmsTwin, (Format-ArmsIso $expMs))

  # b. Render one predicate into the two statements and submit each by path, cache off.
  $renderDir = Join-Path $script:ArmsRoot 'sql/_rendered/bench'
  New-Item -ItemType Directory -Force -Path $renderDir | Out-Null
  $armList = @(
    @{ name = 'A'; file = 'arm_a.sql'; table = $script:ArmsTwin },
    @{ name = 'B'; file = 'arm_b.sql'; table = $script:ArmsGold }
  )
  $bq = Join-Path $PSScriptRoot 'bq.ps1'
  $slice = Get-SliceCommittedMiB (Join-Path $script:ArmsRoot 'docs/costs/run-log.csv')
  if (-not $slice.ok) { Stop-Arms "slice spend: $($slice.reason)" }
  $committedMiB = [int64]$slice.mib
  Write-Host ("slice committed {0} MiB from docs/costs/run-log.csv" -f $committedMiB)
  $results = @()
  foreach ($arm in $armList) {
    $path = Join-Path $renderDir $arm.file
    $text = Get-ArmSql $arm.table $span.firstDay.ToString('yyyy-MM-dd') $span.lastDay.ToString('yyyy-MM-dd')
    Set-Content -Path $path -Value $text -Encoding utf8NoBOM
    $rel = [IO.Path]::GetRelativePath($script:ArmsRoot, $path) -replace '\\', '/'

    # c. Budget before the call: guard plus target must fit the work line.
    $res = Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB $committedMiB -TargetMiB $script:ArmsCapMiB
    if (-not $res.ok) {
      Stop-Arms ("arm {0}: guard {1} + target {2} = {3} MiB does not fit the work line after {4} MiB committed" -f `
          $arm.name, $script:GuardFeeMiB, $script:ArmsCapMiB, $res.reserved, $committedMiB)
    }

    Write-Host ("arm {0}: {1} at cap {2} MiB, cache off" -f $arm.name, $rel, $script:ArmsCapMiB)
    $lines = @(& $bq run $path -MaxBytes $script:ArmsCapBytes -NoCache 6>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    foreach ($line in $lines) { Write-Host "  $line" }
    if ($code -ne 0) { Stop-Arms "arm $($arm.name) exited $code" }
    $jobId = ''
    foreach ($line in $lines) {
      $m = [regex]::Match($line, 'job (fleetiq_[A-Za-z0-9_]+) (ok|FAILED)')
      if ($m.Success) { $jobId = $m.Groups[1].Value }
    }
    if (-not $jobId) { Stop-Arms "arm $($arm.name) printed no job id" }

    $rows = ConvertFrom-ArmRows $lines
    if (-not $rows.ok) { Stop-Arms "arm $($arm.name) result: $($rows.reason)" }

    $jobShow = Invoke-ArmsBq @('show', '--format=json', "--project_id=$($script:ArmsProject)", '-j', $jobId)
    if ($jobShow.ExitCode -ne 0) { Stop-Arms "arm $($arm.name): bq show -j $jobId exited $($jobShow.ExitCode)" }
    $jobObj = $null
    try { $jobObj = ConvertFrom-Json $jobShow.Text } catch { Stop-Arms "arm $($arm.name): job metadata is not JSON" }
    $priorBytes = if ($arm.name -eq 'B') { [int64]$results[0].meta.processed } else { $null }
    $meta = ConvertFrom-ArmMetadata $jobObj $arm.table $script:ArmsCapBytes -SpanDays $(if ($arm.name -eq 'B') { $span.days } else { 0 }) -LessThanBytes $priorBytes
    if (-not $meta.ok) { Stop-Arms "arm $($arm.name) metadata: $($meta.reason)" }

    # Charge what was billed; a number that did not read is charged the cap and withholds PASS.
    $billedMiB = Read-ArmsMib $meta.billed
    $chargeMiB = Get-ProjectedCharge -CapMiB $script:ArmsCapMiB -BilledMiB $billedMiB
    $committedMiB += [int64]$chargeMiB
    $partsText = if ($null -eq $meta.partitions) { 'n/a' } else { "$($meta.partitions)" }
    Write-Host ("arm {0} processed={1} B billed={2} B slots={3} partitions={4} table={5}" -f `
        $arm.name, (Format-ArmsNumber $meta.processed), (Format-ArmsNumber $meta.billed), (Format-ArmsNumber $meta.slots), $partsText, $arm.table)
    $results += [pscustomobject]@{ name = $arm.name; n = [int64]$rows.n; s = $rows.s; meta = $meta; jobId = $jobId; chargeMiB = $chargeMiB }
  }

  # d. The two results must agree with each other and with the recorded selection.
  $a = $results[0]
  $b = $results[1]
  if ($a.n -ne $b.n) { Stop-Arms "arms disagree rows: A=$($a.n) B=$($b.n)" }
  if ($a.n -ne $span.tripRows) { Stop-Arms "arms agree on $($a.n) rows, selection recorded $($span.tripRows)" }
  if ($a.n -le 0) { Stop-Arms "arms agree on $($a.n) rows, expected positive" }
  $cmpSums = Compare-DecimalText $a.s $b.s
  if ($null -eq $cmpSums) { Stop-Arms "arm sums are not decimals: A='$($a.s)' B='$($b.s)'" }
  if ($cmpSums -ne 0) { Stop-Arms "arm sums differ: A='$($a.s)' B='$($b.s)'" }

  Write-Host (Format-ArmsAgreeLine $a.n $a.s)
  Write-Host (Format-PruningLine $b.meta.partitions $span.days)
  return [pscustomobject]@{ A = $a; B = $b; CommittedMiB = [int64]$committedMiB }
}

if ($Arms) {
  try {
    $span = ConvertFrom-ArmDays $FirstDay $LastDay $TripRows
    if (-not $span.ok) { throw "parameters refused: $($span.reason)" }
    Invoke-ArmsRun $span $SelectJob | Out-Null
    exit 0
  } catch {
    Write-Host "REFUSED: bench -Arms stopped: $($_.Exception.Message)" -ForegroundColor Red
    exit 2
  }
}

# --- -Attack (B4): the cap plumbing's offline proof, 0 bytes ----------------------------------
if ($Attack) {
  $script:attackFails = 0
  function Show-Attack([string]$Label, [bool]$Actual, [bool]$Expected) {
    if ($Actual -eq $Expected) { Write-Host ("attack {0} -> OK" -f $Label) }
    else {
      Write-Host ("attack {0} -> FAIL (got {1}, wanted {2})" -f $Label, $Actual, $Expected) -ForegroundColor Red
      $script:attackFails++
    }
  }

  # The bq refusal harness first: it proves a refusal happens before submission and that the fee
  # changes the decision. It sets and restores PATH itself.
  $ga = @(& (Join-Path $PSScriptRoot 'guard-attack.ps1') 6>&1 | ForEach-Object { "$_" })
  $gaCode = $LASTEXITCODE
  foreach ($line in $ga) { Write-Host "  $line" }
  Show-Attack 'guard-attack.ps1 refusal harness' ($gaCode -eq 0) $true

  $shimDir = Join-Path ([IO.Path]::GetTempPath()) ("fleetiq_bench_attack_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
  New-Item -ItemType Directory -Force -Path $shimDir | Out-Null
  $shimBody = @'
if ("$($args[0])" -eq "query") {
  '[{"used":"1073741824"}]'
  exit 0
}
if ("$($args[0])" -eq "show") {
  $jid = ""
  for ($i = 0; $i -lt $args.Count - 1; $i++) { if ("$($args[$i])" -eq "-j") { $jid = "$($args[$i + 1])" } }
  '{"jobReference":{"projectId":"fleetiq-analytics-2026","jobId":"' + $jid + '"},"status":{"state":"DONE"},"statistics":{"query":{"totalBytesBilled":"20971520"}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'
  exit 0
}
exit 2
'@
  Set-Content -Path (Join-Path $shimDir 'bq.ps1') -Value $shimBody -NoNewline
  Set-Content -Path (Join-Path $shimDir 'bq.cmd') -Value '@powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0bq.ps1" %*' -NoNewline
  Set-Content -Path (Join-Path $shimDir 'bq') -Value "#!/usr/bin/env bash`nexec pwsh -NoProfile -File `"`$(dirname `"`$0`")/bq.ps1`" `"`$@`"" -NoNewline

  $oldPath = $env:PATH
  $env:PATH = $shimDir + [IO.Path]::PathSeparator + $oldPath
  try {
    $resolved = Get-Command bq -ErrorAction SilentlyContinue
    Show-Attack 'the shim is first on PATH' ([bool]($resolved -and ("$($resolved.Source)" -like "$shimDir*"))) $true

    # The guard fee comes through the real wrapper into a throwaway ledger, never the real one.
    $attackLedger = Join-Path $shimDir 'run-log.csv'
    $out = @(& (Join-Path $PSScriptRoot 'bq.ps1') q 'SELECT 1 AS ok' -MaxBytes 33554432 -LogPath $attackLedger 6>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    Show-Attack 'one capped call passes through the real wrapper' ($code -eq 0) $true
    $feeMiB = [int64]0
    if (Test-Path $attackLedger) {
      $feeRows = @(Import-Csv $attackLedger | Where-Object { $_.file -eq 'guard:information_schema' })
      if ($feeRows.Count -eq 1 -and "$($feeRows[0].bytes_billed)" -match '^[0-9]+$') {
        $feeMiB = [int64][Math]::Ceiling([double]$feeRows[0].bytes_billed / 1MB)
      }
    }
    Show-Attack 'the guard fee reads as 20 MiB from the ledger' ($feeMiB -eq 20) $true

    # (a) The fee is charged: a reservation that fits at 19 MiB committed refuses at 20.
    $before = Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 19 -TargetMiB 1673
    $after = Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 20 -TargetMiB 1673
    Show-Attack 'the fee moves the reservation boundary by its own bill' (($before.ok) -and (-not $after.ok)) $true

    # (b) The twin and arms cannot reach the 256 MiB cleanup reserve.
    $early = Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 1045 -TargetMiB 128
    $full = Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB (Get-BudgetLine 'work') -TargetMiB 0
    $dip = Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 1692 -TargetMiB 16
    $drop = Test-Reservation -LineMiB (Get-BudgetLine 'cleanup') -CommittedMiB 0 -TargetMiB 16
    $witness = Test-Reservation -LineMiB (Get-BudgetLine 'cleanup') -CommittedMiB 116 -TargetMiB 16
    $third = Test-Reservation -LineMiB (Get-BudgetLine 'cleanup') -CommittedMiB 232 -TargetMiB 16
    Show-Attack 'the pre-cleanup calls still fit the work line' ($early.ok) $true
    Show-Attack 'the work line cannot lend the cleanup reserve' ((-not $full.ok) -and (-not $dip.ok)) $true
    Show-Attack 'drop and witness draw 116 + 116 of 256 MiB, a third refuses' (($drop.ok) -and ($witness.ok) -and (-not $third.ok)) $true

    # (c) An unreadable bill is the full cap, and that withholds PASS.
    $charged = Get-ProjectedCharge -CapMiB 1 -BilledMiB $null
    $unread = Get-SpendVerdict -TotalMiB 400 -Unverified @('fleetiq_attack_probe')
    $over = Get-SpendVerdict -TotalMiB 3000
    $clean = Get-SpendVerdict -TotalMiB 400
    Show-Attack 'an unreadable bill is charged its full cap' ($charged -eq 1) $true
    Show-Attack 'an unread job withholds PASS' (-not $unread.ok) $true
    Show-Attack 'spend above the allowance withholds PASS' (-not $over.ok) $true
    Show-Attack 'a read spend within the allowance passes' ($clean.ok) $true
  } finally {
    $env:PATH = $oldPath
    Remove-Item -Path $shimDir -Recurse -Force -ErrorAction SilentlyContinue
  }
  if ($script:attackFails -gt 0) { Write-Host "bench attack FAIL ($($script:attackFails))" -ForegroundColor Red; exit 1 }
  Write-Host 'bench attack OK'
  exit 0
}

# --- -Run (B4/B5): the plan's whole live slice, one process, drop on every path ---------------
if ($Run) {
  $runRoot = Split-Path -Parent $PSScriptRoot
  $runProject = 'fleetiq-analytics-2026'
  $runTwin = "$runProject.bench.zone_daily_unpartitioned"
  $runGold = "$runProject.gold.zone_daily"
  $runLedger = Join-Path $runRoot 'docs/costs/run-log.csv'
  $runRender = Join-Path $runRoot 'sql/_rendered/bench'
  $runBq = Join-Path $PSScriptRoot 'bq.ps1'
  $runInv = [Globalization.CultureInfo]::InvariantCulture
  $runJobs = [ordered]@{}
  $script:TwinOwned = $false
  $runError = $null

  function Stop-Run([string]$Reason) { throw $Reason }
  function Format-RunIso([int64]$Ms) { [DateTimeOffset]::FromUnixTimeMilliseconds($Ms).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') }
  function Invoke-RunBq([string[]]$Arguments) {
    $code = -1
    $text = ''
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
      $text = (& bq @Arguments 2>&1 | ForEach-Object { "$_" }) -join [Environment]::NewLine
      $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $prev }
    [pscustomobject]@{ Command = ('bq ' + ($Arguments -join ' ')); ExitCode = $code; Text = $text }
  }
  function Get-RunCommittedMiB {
    $s = Get-SliceCommittedMiB $runLedger
    if (-not $s.ok) { Stop-Run "slice spend: $($s.reason)" }
    return [int64]$s.mib
  }
  function Assert-RunBudget([string]$Phase, [int64]$TargetMiB, [int64]$CommittedMiB) {
    $res = Test-Reservation -LineMiB (Get-BudgetLine $Phase) -CommittedMiB $CommittedMiB -TargetMiB $TargetMiB
    if (-not $res.ok) {
      Stop-Run ("{0}: guard {1} + target {2} = {3} MiB does not fit the {0} line after {4} MiB committed" -f `
          $Phase, $script:GuardFeeMiB, $TargetMiB, $res.reserved, $CommittedMiB)
    }
  }
  function Get-RunJobId($Lines) {
    $id = ''
    foreach ($line in $Lines) {
      $m = [regex]::Match("$line", 'job (fleetiq_[A-Za-z0-9_]+) (ok|FAILED)')
      if ($m.Success) { $id = $m.Groups[1].Value }
    }
    return $id
  }
  function Get-RunBill($JobId, [int64]$CapBytes) {
    # The ledger row is the bill of record; a blank is the cap and withholds PASS.
    $row = Get-LedgerRowForJob (Get-Content $runLedger) $JobId
    if (-not $row.ok) { Stop-Run "ledger: $($row.reason)" }
    if ("$($row.billed)".Trim() -match '^[0-9]+$') {
      return [pscustomobject]@{ MiB = [int64][Math]::Ceiling([double]$row.billed / 1MB); Read = $true }
    }
    return [pscustomobject]@{ MiB = [int64][Math]::Ceiling([double]$CapBytes / 1MB); Read = $false }
  }

  try {
    if (-not (Get-Command bq -ErrorAction SilentlyContinue)) { Stop-Run 'bq is not on PATH' }
    New-Item -ItemType Directory -Force -Path $runRender | Out-Null

    # 1. Selection at 32 MiB: the record every later assertion leans on.
    Assert-RunBudget 'work' 32 (Get-RunCommittedMiB)
    Write-Host 'selection: sql/bench/select_month.sql at cap 32 MiB, cache off'
    $selPath = Join-Path $runRoot 'sql/bench/select_month.sql'
    $selLines = @(& $runBq run $selPath -MaxBytes 33554432 -NoCache 6>&1 | ForEach-Object { "$_" })
    $selCode = $LASTEXITCODE
    foreach ($line in $selLines) { Write-Host "  $line" }
    if ($selCode -ne 0) { Stop-Run "the selection exited $selCode" }
    $selJob = Get-RunJobId $selLines
    if (-not $selJob) { Stop-Run 'the selection printed no job id' }
    $runJobs['selection'] = $selJob
    $selRow = ConvertFrom-SelectionCsv $selLines
    if (-not $selRow.ok) { Stop-Run "the selection result: $($selRow.reason)" }
    $selLedger = Get-LedgerRowForJob (Get-Content $runLedger) $selJob
    if (-not $selLedger.ok) { Stop-Run "selection ledger: $($selLedger.reason)" }
    $selShow = Invoke-RunBq @('show', '--format=json', "--project_id=$runProject", '-j', $selJob)
    if ($selShow.ExitCode -ne 0) { Stop-Run "bq show -j $selJob exited $($selShow.ExitCode)" }
    $selObj = $null
    try { $selObj = ConvertFrom-Json $selShow.Text } catch { Stop-Run 'selection job metadata is not JSON' }
    $selStamp = Test-SelectionJob $selObj $selJob 33554432 $selLedger.sha256
    if (-not $selStamp.ok) { Stop-Run "selection job: $($selStamp.reason)" }
    Write-Host (Format-SelectionLine $selRow.month $selRow.trip_rows $selRow.firstDay $selRow.lastDay $selJob)

    # 2-3. Admission and the twin, then the two arms: the same functions -Twin and -Arms run.
    $twinCtx = Invoke-TwinBuild
    $runJobs['twin'] = $twinCtx.JobId
    $span = ConvertFrom-ArmDays $selRow.firstDay.ToString('yyyy-MM-dd') $selRow.lastDay.ToString('yyyy-MM-dd') "$($selRow.trip_rows)"
    if (-not $span.ok) { Stop-Run "selection does not span a month: $($span.reason)" }
    $armsOut = Invoke-ArmsRun $span $selJob
    $runJobs['arm A'] = $armsOut.A.jobId
    $runJobs['arm B'] = $armsOut.B.jobId

    # 4. Refusal probe: arm B's statement again at exactly 1,048,576 bytes.
    $armB = Join-Path $runRender 'arm_b.sql'
    if (-not (Test-Path $armB)) { Stop-Run 'arm B was not rendered' }
    Assert-RunBudget 'work' 1 (Get-RunCommittedMiB)
    Write-Host ('refusal probe: {0} at cap 1,048,576 B, cache off' -f ([IO.Path]::GetRelativePath($runRoot, $armB) -replace '\\', '/'))
    $probeLines = @(& $runBq run $armB -MaxBytes 1048576 -NoCache 6>&1 | ForEach-Object { "$_" })
    $probeCode = $LASTEXITCODE
    foreach ($line in $probeLines) { Write-Host "  $line" }
    $probeJob = Get-RunJobId $probeLines
    $probeShow = if ($probeJob) { Invoke-RunBq @('show', '--format=json', "--project_id=$runProject", '-j', $probeJob) } else { $null }
    $probeShowText = if ($null -ne $probeShow) { $probeShow.Text } else { '' }
    $verdict = Get-RefusalVerdict $probeCode $probeJob $probeShowText 1048576
    if (-not $verdict.ok) { Stop-Run "the refusal probe: $($verdict.reason)" }
    $runJobs['refusal probe'] = $probeJob
    Write-Host ("refusal exit=1 cap=1048576 job={0} OK" -f $probeJob)

    # 5. Drop and absence proofs, then the spend line. Cleanup runs below on every path.
  } catch {
    $runError = $_.Exception.Message
  }

  if ($script:TwinOwned) {
    try {
      # The dead-man switch is evidenced before the drop.
      $twinShow = Invoke-RunBq @('show', '--format=json', "--project_id=$runProject", 'bench.zone_daily_unpartitioned')
      $twinExp = [int64]0
      if ($twinShow.ExitCode -eq 0) {
        try { $twinExp = [int64]$((ConvertFrom-Json $twinShow.Text).expirationTime) } catch { $twinExp = 0 }
      }
      if ($twinExp -gt 0) { Write-Host ("twin exp={0} quoted before the drop" -f (Format-RunIso $twinExp)) }

      $dropPath = Join-Path $runRender 'drop_twin.sql'
      Set-Content -Path $dropPath -Value ("DROP TABLE IF EXISTS ``{0}.bench.zone_daily_unpartitioned``" -f $runProject) -Encoding utf8NoBOM
      Assert-RunBudget 'cleanup' 16 ([int64]0)
      $dropLines = @(& $runBq run $dropPath -MaxBytes 16777216 6>&1 | ForEach-Object { "$_" })
      $dropCode = $LASTEXITCODE
      foreach ($line in $dropLines) { Write-Host "  $line" }
      if ($dropCode -ne 0) { Stop-Run "the drop exited $dropCode" }
      $dropJob = Get-RunJobId $dropLines
      if (-not $dropJob) { Stop-Run 'the drop printed no job id' }
      $runJobs['drop'] = $dropJob
      $dropBill = Get-RunBill $dropJob 16777216
      Assert-RunBudget 'cleanup' 16 $dropBill.MiB
      Write-Host "drop job $dropJob OK"

      $witnessSql = @'
SELECT FORMAT('scratch=%d witnesses=%d',
              COUNTIF(table_name = 'zone_daily_unpartitioned'),
              COUNTIF(table_name IN ('classification', 'rule_fixture')))
FROM `fleetiq-analytics-2026.bench.INFORMATION_SCHEMA.TABLES`
'@
      $witnessPath = Join-Path $runRender 'witness.sql'
      Set-Content -Path $witnessPath -Value $witnessSql -Encoding utf8NoBOM
      $witnessLines = @(& $runBq run $witnessPath -MaxBytes 16777216 -NoCache 6>&1 | ForEach-Object { "$_" })
      $witnessCode = $LASTEXITCODE
      foreach ($line in $witnessLines) { Write-Host "  $line" }
      if ($witnessCode -ne 0) { Stop-Run "the witness probe exited $witnessCode" }
      $witnessJob = Get-RunJobId $witnessLines
      if (-not $witnessJob) { Stop-Run 'the witness probe printed no job id' }
      $runJobs['witness'] = $witnessJob
      $witness = Get-WitnessVerdict $witnessLines
      if (-not $witness.ok) { Stop-Run "the witness probe: $($witness.reason)" }
      Write-Host ("scratch=0 witnesses=2 job={0} OK" -f $witnessJob)

      $absent = Invoke-RunBq @('show', '--format=json', "--project_id=$runProject", 'bench.zone_daily_unpartitioned')
      $notFound = Test-NotFoundText $absent.ExitCode $absent.Text
      if (-not $notFound.ok) {
        Stop-Run ("bq show still returns the twin or prints another error (exit {0}): {1}" -f `
            $absent.ExitCode, (($absent.Text -replace '\s+', ' ').Trim()))
      }
      Write-Host ("bq show: {0} OK" -f $notFound.expected)
    } catch {
      if (-not $runError) { $runError = "cleanup: $($_.Exception.Message)" }
      else { Write-Host "cleanup also failed: $($_.Exception.Message)" -ForegroundColor Red }
    }
  } else {
    Write-Host 'cleanup: the twin was never owned; nothing to drop'
  }

  if ($runError) {
    Write-Host "REFUSED: bench -Run stopped: $runError" -ForegroundColor Red
    exit 2
  }

  $final = Get-SliceCommittedMiB $runLedger
  if (-not $final.ok) { Write-Host "REFUSED: bench -Run spend: $($final.reason)" -ForegroundColor Red; exit 2 }
  $unverified = @()
  foreach ($key in $runJobs.Keys) {
    $row = Get-LedgerRowForJob (Get-Content $runLedger) $runJobs[$key]
    if (-not $row.ok) { Write-Host "REFUSED: bench -Run spend: $($row.reason)" -ForegroundColor Red; exit 2 }
    if ("$($row.billed)".Trim() -eq '') { $unverified += "$key ($($runJobs[$key]))" }
  }
  $spend = Get-SpendVerdict -TotalMiB $final.mib -Unverified $unverified
  if (-not $spend.ok) {
    Write-Host ("spend unverified: {0}" -f $spend.reason) -ForegroundColor Red
    exit 2
  }
  Write-Host ("spend {0} MiB <= {1} MiB verified OK" -f $final.mib, $script:BenchTotalMiB)
  Write-Host 'bench PASS'
  exit 0
}

# --- self-test: no bq call, no network, 0 bytes ---------------------------------------------
$script:fails = 0
function Show([string]$label, [bool]$actual, [bool]$expected) {
  if ($actual -eq $expected) { Write-Host ("bench-selftest {0} -> {1} OK" -f $label, $(if ($actual) { 'accept' } else { 'REFUSE' })) }
  else { Write-Host ("bench-selftest {0} -> {1}, expected {2} FAIL" -f $label, $(if ($actual) { 'accept' } else { 'REFUSE' }), $(if ($expected) { 'accept' } else { 'REFUSE' })) -ForegroundColor Red; $script:fails++ }
}

$good = @{ month = '2026-03'; first_day = '2026-03-01'; last_day = '2026-03-31'; trip_rows = '42' }
$parsedGood = ConvertFrom-SelectionRows @($good)
Show 'selection one well-formed row'            $parsedGood.ok $true
Show 'selection parses month, days and count'   ($parsedGood.month -eq '2026-03' -and $parsedGood.trip_rows -eq 42 -and
                                                  $parsedGood.firstDay -eq [datetime]'2026-03-01' -and
                                                  $parsedGood.lastDay -eq [datetime]'2026-03-31') $true

Show 'selection missing row refused'            (ConvertFrom-SelectionRows @()).ok $false
Show 'selection two rows refused'               (ConvertFrom-SelectionRows @($good, $good)).ok $false
Show 'selection bad month refused'              (ConvertFrom-SelectionRows @(@{ month = '2026-13'; first_day = '2026-03-01'; last_day = '2026-03-31'; trip_rows = '42' })).ok $false
Show 'selection single-digit month refused'     (ConvertFrom-SelectionRows @(@{ month = '2026-3'; first_day = '2026-03-01'; last_day = '2026-03-31'; trip_rows = '42' })).ok $false
Show 'selection reversed days refused'          (ConvertFrom-SelectionRows @(@{ month = '2026-03'; first_day = '2026-03-31'; last_day = '2026-03-01'; trip_rows = '42' })).ok $false
Show 'selection day outside month refused'      (ConvertFrom-SelectionRows @(@{ month = '2026-02'; first_day = '2026-02-01'; last_day = '2026-03-01'; trip_rows = '42' })).ok $false
Show 'selection unparseable day refused'        (ConvertFrom-SelectionRows @(@{ month = '2026-03'; first_day = 'not-a-date'; last_day = '2026-03-31'; trip_rows = '42' })).ok $false
Show 'selection missing day refused'            (ConvertFrom-SelectionRows @(@{ month = '2026-03'; last_day = '2026-03-31'; trip_rows = '42' })).ok $false
Show 'selection zero count refused'             (ConvertFrom-SelectionRows @(@{ month = '2026-03'; first_day = '2026-03-01'; last_day = '2026-03-31'; trip_rows = '0' })).ok $false
Show 'selection negative count refused'         (ConvertFrom-SelectionRows @(@{ month = '2026-03'; first_day = '2026-03-01'; last_day = '2026-03-31'; trip_rows = '-5' })).ok $false
Show 'selection non-numeric count refused'      (ConvertFrom-SelectionRows @(@{ month = '2026-03'; first_day = '2026-03-01'; last_day = '2026-03-31'; trip_rows = 'many' })).ok $false
Show 'selection decimal count refused'          (ConvertFrom-SelectionRows @(@{ month = '2026-03'; first_day = '2026-03-01'; last_day = '2026-03-31'; trip_rows = '42.0' })).ok $false

# The plan's seven wrapper calls, guard fee plus target cap (tasks/plan-m02b.md §Spend).
$preCalls = @(
  @{ name = 'selection';    target = 32 },
  @{ name = 'twin build';   target = 256 },
  @{ name = 'arm A';        target = 128 },
  @{ name = 'arm B';        target = 128 },
  @{ name = 'refusal probe'; target = 1 }
)
$cleanupCalls = @(
  @{ name = 'drop';          target = 16 },
  @{ name = 'witness probe'; target = 16 }
)
$pre = [int64]0
foreach ($c in $preCalls) { $pre += ($script:GuardFeeMiB + $c.target) }
$cleanup = [int64]0
foreach ($c in $cleanupCalls) { $cleanup += ($script:GuardFeeMiB + $c.target) }

Show 'spend total line is 2048 MiB'             ($script:BenchTotalMiB -eq 2048) $true
Show 'spend work line is 1792 MiB'              ((Get-BudgetLine 'work') -eq 1792) $true
Show 'spend cleanup line is 256 MiB'            ((Get-BudgetLine 'cleanup') -eq 256) $true
Show 'spend pre-cleanup reservations 1045'      ($pre -eq 1045) $true
Show 'spend cleanup reservations 232'           ($cleanup -eq 232) $true
Show 'spend pre-cleanup fits the work line'     (Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 0 -GuardMiB 0 -TargetMiB 1045).ok $true
Show 'spend cleanup fits the reserve'           (Test-Reservation -LineMiB (Get-BudgetLine 'cleanup') -CommittedMiB 0 -GuardMiB 0 -TargetMiB 232).ok $true
Show 'spend whole plan 1277 <= 2048'            (($pre + $cleanup) -le $script:BenchTotalMiB) $true

Show 'spend twin 356 fits an empty work line'   (Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 0 -TargetMiB 256).ok $true
Show 'spend arm 228 fits after 1045 spent'      (Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 1045 -TargetMiB 128).ok $true
Show 'spend reservation past the work line refused' (Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 1693 -TargetMiB 0).ok $false
Show 'spend twin cannot draw on the reserve'    (Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 1792 -TargetMiB 256).ok $false
Show 'spend drop 116 fits the reserve'          (Test-Reservation -LineMiB (Get-BudgetLine 'cleanup') -CommittedMiB 0 -TargetMiB 16).ok $true
Show 'spend witness 116 fits after drop'        (Test-Reservation -LineMiB (Get-BudgetLine 'cleanup') -CommittedMiB 116 -TargetMiB 16).ok $true
Show 'spend third cleanup call refused'         (Test-Reservation -LineMiB (Get-BudgetLine 'cleanup') -CommittedMiB 232 -TargetMiB 16).ok $false
Show 'spend negative target refused'            (Test-Reservation -LineMiB (Get-BudgetLine 'work') -CommittedMiB 0 -TargetMiB -1).ok $false

Show 'charge unknown bills the full cap'        ((Get-ProjectedCharge -CapMiB 256 -BilledMiB $null) -eq 256) $true
Show 'charge empty bills the full cap'          ((Get-ProjectedCharge -CapMiB 256 -BilledMiB '') -eq 256) $true
Show 'charge read bills the read value'         ((Get-ProjectedCharge -CapMiB 256 -BilledMiB 3) -eq 3) $true

$proj = ConvertTo-ProjectionBytes (ConvertFrom-Json '{"numBytes":"402813"}')
Show 'projection numBytes parses'               $proj.ok $true
Show 'projection bytes read as typed integer'   ($proj.bytes -eq 402813) $true
Show 'projection null numBytes refused'         (ConvertTo-ProjectionBytes (ConvertFrom-Json '{"numBytes":null}')).ok $false
Show 'projection absent numBytes refused'       (ConvertTo-ProjectionBytes (ConvertFrom-Json '{"numRows":"1"}')).ok $false
Show 'projection zero numBytes refused'         (ConvertTo-ProjectionBytes (ConvertFrom-Json '{"numBytes":"0"}')).ok $false
Show 'projection negative numBytes refused'     (ConvertTo-ProjectionBytes (ConvertFrom-Json '{"numBytes":"-1"}')).ok $false
Show 'projection non-numeric numBytes refused'  (ConvertTo-ProjectionBytes (ConvertFrom-Json '{"numBytes":"lots"}')).ok $false
Show 'projection grouped numBytes refused'      (ConvertTo-ProjectionBytes (ConvertFrom-Json '{"numBytes":"402,813"}')).ok $false

# --- arms: dates, decimals, CSV, job metadata, ledger, selection stamp ------------------------
$spanGood = ConvertFrom-ArmDays '2019-05-01' '2019-05-31' '7359'
Show 'arm days one month parses'                 $spanGood.ok $true
Show 'arm days span is 31'                       ($spanGood.days -eq 31) $true
Show 'arm days month is 2019-05'                 ($spanGood.month -eq '2019-05') $true
Show 'arm days trip rows typed'                  ($spanGood.tripRows -eq 7359) $true
Show 'arm days single day accepted'              ((ConvertFrom-ArmDays '2019-05-07' '2019-05-07' '1').days -eq 1) $true
Show 'arm days reversed refused'                 (ConvertFrom-ArmDays '2019-05-31' '2019-05-01' '1').ok $false
Show 'arm days two months refused'               (ConvertFrom-ArmDays '2019-05-01' '2019-06-01' '1').ok $false
Show 'arm days bad date refused'                 (ConvertFrom-ArmDays '2019-5-1' '2019-05-31' '1').ok $false
Show 'arm days zero rows refused'                (ConvertFrom-ArmDays '2019-05-01' '2019-05-31' '0').ok $false
Show 'arm days non-numeric rows refused'         (ConvertFrom-ArmDays '2019-05-01' '2019-05-31' 'many').ok $false

Show 'decimal trailing zeros equal'              ((Compare-DecimalText '123.4500' '123.45') -eq 0) $true
Show 'decimal leading zeros equal'               ((Compare-DecimalText '0010' '10') -eq 0) $true
Show 'decimal shorter is less'                   ((Compare-DecimalText '2' '10') -eq -1) $true
Show 'decimal longer fraction is greater'        ((Compare-DecimalText '1.10001' '1.1') -eq 1) $true
Show 'decimal malformed is null'                 ($null -eq (Compare-DecimalText 'abc' '1')) $true
Show 'decimal negative zero is zero'             ((Compare-DecimalText '-0' '0') -eq 0) $true

$rowsGood = ConvertFrom-ArmRows @('guard: month-to-date billed 43.22 GiB', 'n,s', '7359,123456789.12', 'job fleetiq_x ok billed 10.00 MiB')
Show 'arm rows parse one row'                    ($rowsGood.ok -and $rowsGood.n -eq 7359) $true
Show 'arm rows keep the decimal text'            ($rowsGood.s -eq '123456789.12') $true
Show 'arm rows without header refused'           (ConvertFrom-ArmRows @('7359,1.00')).ok $false
Show 'arm rows two data rows refused'            (ConvertFrom-ArmRows @('n,s', '1,1.0', '2,2.0')).ok $false

$metaJson = '{"configuration":{"query":{"useQueryCache":false,"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":["fleetiq-analytics-2026:bench.zone_daily_unpartitioned"],"totalBytesProcessed":"32001965","totalBytesBilled":"32505856","totalSlotMs":"1200"}}}'
$armMeta = ConvertFrom-ArmMetadata (ConvertFrom-Json $metaJson) 'fleetiq-analytics-2026.bench.zone_daily_unpartitioned' 134217728
Show 'arm metadata parses'                       $armMeta.ok $true
Show 'arm metadata processed typed'              ($armMeta.processed -eq 32001965) $true
Show 'arm metadata slots typed'                  ($armMeta.slots -eq 1200) $true
Show 'arm metadata absent cache refused'         (ConvertFrom-ArmMetadata (ConvertFrom-Json '{"configuration":{"query":{"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":["a:bench.x"],"totalBytesProcessed":"1","totalBytesBilled":"1","totalSlotMs":"1"}}}') 'a.bench.x' 134217728).ok $false
Show 'arm metadata cache true refused'           (ConvertFrom-ArmMetadata (ConvertFrom-Json '{"configuration":{"query":{"useQueryCache":true,"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":["a:bench.x"],"totalBytesProcessed":"1","totalBytesBilled":"1","totalSlotMs":"1"}}}') 'a.bench.x' 134217728).ok $false
Show 'arm metadata two tables refused'           (ConvertFrom-ArmMetadata (ConvertFrom-Json '{"configuration":{"query":{"useQueryCache":false,"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":["a:bench.x","b:gold.y"],"totalBytesProcessed":"1","totalBytesBilled":"1","totalSlotMs":"1"}}}') 'a.bench.x' 134217728).ok $false
Show 'arm metadata missing slots refused'        (ConvertFrom-ArmMetadata (ConvertFrom-Json '{"configuration":{"query":{"useQueryCache":false,"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":["a:bench.x"],"totalBytesProcessed":"1","totalBytesBilled":"1"}}}') 'a.bench.x' 134217728).ok $false
Show 'arm B partitions over span refused'        (ConvertFrom-ArmMetadata (ConvertFrom-Json '{"configuration":{"query":{"useQueryCache":false,"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":["a:gold.y"],"totalBytesProcessed":"1","totalBytesBilled":"1","totalSlotMs":"1","totalPartitionsProcessed":"32"}}}') 'a.gold.y' 134217728 -SpanDays 31).ok $false
Show 'arm B not below arm A refused'             (ConvertFrom-ArmMetadata (ConvertFrom-Json '{"configuration":{"query":{"useQueryCache":false,"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":["a:gold.y"],"totalBytesProcessed":"100","totalBytesBilled":"1","totalSlotMs":"1","totalPartitionsProcessed":"31"}}}') 'a.gold.y' 134217728 -SpanDays 31 -LessThanBytes 100).ok $false

$ledgerLines = @(
  'ts,file,job_id,bytes_processed,bytes_billed,elapsed_ms,cap_bytes,sha256',
  '2026-12-04T03:14:54.1754023+02:00,sql/bench/select_month.sql,fleetiq_20261204_031439_075318,3222504,10485760,8301,33554432,2e8301a43d1f32aa3211ccaeea5d07197d0add3af37f47c7aa8ce24321a5e5fe'
)
$ledgerHit = Get-LedgerRowForJob $ledgerLines 'fleetiq_20261204_031439_075318'
Show 'ledger row found by job'                   $ledgerHit.ok $true
Show 'ledger row carries select_month'           ($ledgerHit.file -eq 'sql/bench/select_month.sql') $true
Show 'ledger missing job refused'                (Get-LedgerRowForJob $ledgerLines 'fleetiq_20261204_000000_000000').ok $false

$selJson = '{"jobReference":{"jobId":"fleetiq_20261204_031439_075318"},"configuration":{"query":{"maximumBytesBilled":"33554432","query":"-- fleetiq-file:sql/bench/select_month.sql sha256:2e8301a43d1f32aa3211ccaeea5d07197d0add3af37f47c7aa8ce24321a5e5fe\nSELECT 1"}}}'
Show 'selection job stamp matches'               (Test-SelectionJob (ConvertFrom-Json $selJson) 'fleetiq_20261204_031439_075318' 33554432 '2e8301a43d1f32aa3211ccaeea5d07197d0add3af37f47c7aa8ce24321a5e5fe').ok $true
Show 'selection job wrong hash refused'          (Test-SelectionJob (ConvertFrom-Json $selJson) 'fleetiq_20261204_031439_075318' 33554432 (('0' * 64) -join '')).ok $false

$invCulture = [Globalization.CultureInfo]::InvariantCulture
$lineFirst = [datetime]::ParseExact('2019-05-01', 'yyyy-MM-dd', $invCulture)
$lineLast = [datetime]::ParseExact('2019-05-31', 'yyyy-MM-dd', $invCulture)
Show 'line selection renders exactly'            ((Format-SelectionLine '2019-05' 7359 $lineFirst $lineLast 'fleetiq_test') -ceq 'selection 2019-05 7359 rows 2019-05-01..2019-05-31 job=fleetiq_test OK') $true
Show 'line arms agree renders exactly'           ((Format-ArmsAgreeLine 7359 '123456.78') -ceq 'arms agree rows=7359 fare=123456.78 OK') $true
Show 'line pruning renders exactly'              ((Format-PruningLine 31 31) -ceq 'pruning partitions=31 <= 31 OK, bytes < arm A OK') $true

$paramSweep = Test-ParameterCollisions $PSCommandPath @('SelfTest', 'Twin', 'Arms', 'Attack', 'Run', 'SelectJob', 'FirstDay', 'LastDay', 'TripRows')
Show 'no assignment reuses a parameter name'     $paramSweep.ok $true
if (-not $paramSweep.ok) { Write-Host ("  collides: " + ($paramSweep.hits -join '; ')) -ForegroundColor Red }

# --- selection CSV, refusal, witness, not-found, spend verdicts ------------------------------
$goodSel = ConvertFrom-SelectionCsv @('month,first_day,last_day,trip_rows', '2019-05,2019-05-01,2019-05-31,7359', 'job fleetiq_x ok')
Show 'selection CSV one well-formed row accepted' ($goodSel.ok -and ($goodSel.month -eq '2019-05') -and ($goodSel.trip_rows -eq 7359)) $true
Show 'selection CSV two rows refused'           ((ConvertFrom-SelectionCsv @('month,first_day,last_day,trip_rows', '2019-05,2019-05-01,2019-05-31,7359', '2019-06,2019-06-01,2019-06-30,10')).ok) $false
Show 'selection CSV bad month refused'          ((ConvertFrom-SelectionCsv @('month,first_day,last_day,trip_rows', '2019-13,2019-13-01,2019-13-31,1')).ok) $false
Show 'selection CSV unordered days refused'     ((ConvertFrom-SelectionCsv @('month,first_day,last_day,trip_rows', '2019-05,2019-05-31,2019-05-01,1')).ok) $false
Show 'selection CSV non-positive count refused' ((ConvertFrom-SelectionCsv @('month,first_day,last_day,trip_rows', '2019-05,2019-05-01,2019-05-31,-1')).ok) $false
Show 'selection CSV missing column refused'     ((ConvertFrom-SelectionCsv @('month,first_day,last_day', '2019-05,2019-05-01,2019-05-31')).ok) $false

$probeJson = '{"configuration":{"query":{"maximumBytesBilled":"1048576"}},"status":{"errorResult":{"message":"Query exceeded limit for bytes billed: 1048576. 0 bytes processed."}}}'
Show 'refusal full proof accepted'              (Get-RefusalVerdict 1 'fleetiq_probe' $probeJson 1048576).ok $true
Show 'refusal guard exit 2 refused'             (Get-RefusalVerdict 2 '' $probeJson 1048576).ok $false
Show 'refusal wrong cap refused'                (Get-RefusalVerdict 1 'fleetiq_probe' '{"configuration":{"query":{"maximumBytesBilled":"1048575"}},"status":{"errorResult":{"message":"Query exceeded limit for bytes billed: 1048576"}}}' 1048576).ok $false
Show 'refusal missing job id refused'           (Get-RefusalVerdict 1 '' $probeJson 1048576).ok $false
Show 'refusal other error text refused'         (Get-RefusalVerdict 1 'fleetiq_probe' '{"configuration":{"query":{"maximumBytesBilled":"1048576"}},"status":{"errorResult":{"message":"Access Denied: Table"}}}' 1048576).ok $false

Show 'witness exact row accepted'               (Get-WitnessVerdict @('scratch=0 witnesses=2')).ok $true
Show 'witness scratch=1 refused'                (Get-WitnessVerdict @('scratch=1 witnesses=2')).ok $false
Show 'witness one witness refused'              (Get-WitnessVerdict @('scratch=0 witnesses=1')).ok $false
Show 'witness bare zero refused'                (Get-WitnessVerdict @('0')).ok $false
Show 'witness junk refused'                     (Get-WitnessVerdict @('job fleetiq_x ok')).ok $false

$notFoundText = "BigQuery error in show operation: Not found: Table fleetiq-`r`nanalytics-2026:bench.zone_daily_unpartitioned"
Show 'not-found captured two-line text accepted' (Test-NotFoundText 2 $notFoundText).ok $true
Show 'not-found one line with the location clause accepted' (Test-NotFoundText 2 'Not found: Table fleetiq-analytics-2026:bench.zone_daily_unpartitioned was not found in location US').ok $true
Show 'not-found Access Denied refused'          (Test-NotFoundText 2 'Access Denied: Table fleetiq-analytics-2026:bench.zone_daily_unpartitioned').ok $false
Show 'not-found other table refused'            (Test-NotFoundText 2 'Not found: Table fleetiq-analytics-2026:bench.other_table').ok $false
Show 'not-found unrelated error refused'        (Test-NotFoundText 1 'BigQuery error in show operation: Syntax error: Unexpected keyword').ok $false

Show 'spend all read within the allowance verified' (Get-SpendVerdict -TotalMiB 275).ok $true
Show 'spend unread bill withholds'              (Get-SpendVerdict -TotalMiB 275 -Unverified @('fleetiq_probe')).ok $false
Show 'spend over the allowance withholds'       (Get-SpendVerdict -TotalMiB 2049).ok $false

Show 'reference table string colon form'         ((Get-ReferenceTable 'p:d.t') -eq 'p.d.t') $true
Show 'reference table string dot form'           ((Get-ReferenceTable 'p.d.t') -eq 'p.d.t') $true
Show 'reference table object form'               ((Get-ReferenceTable (ConvertFrom-Json '{"projectId":"p","datasetId":"d","tableId":"t"}')) -eq 'p.d.t') $true
Show 'reference table malformed object refused'  ($null -eq (Get-ReferenceTable (ConvertFrom-Json '{"projectId":"p","datasetId":"d"}'))) $true
Show 'reference table junk refused'              ($null -eq (Get-ReferenceTable 'not a table')) $true
$metaObjJson = '{"configuration":{"query":{"useQueryCache":false,"maximumBytesBilled":"134217728"}},"statistics":{"query":{"referencedTables":[{"projectId":"fleetiq-analytics-2026","datasetId":"bench","tableId":"zone_daily_unpartitioned"}],"totalBytesProcessed":"100","totalBytesBilled":"100","totalSlotMs":"1"}}}'
Show 'arm metadata object reference accepted'    (ConvertFrom-ArmMetadata (ConvertFrom-Json $metaObjJson) 'fleetiq-analytics-2026.bench.zone_daily_unpartitioned' 134217728).ok $true

$sliceCsv = Join-Path $env:TEMP ("bench-slice-" + [guid]::NewGuid().ToString('N') + ".csv")
$noBenchCsv = Join-Path $env:TEMP ("bench-noslice-" + [guid]::NewGuid().ToString('N') + ".csv")
$sha = (('a' * 64) -join '')
$shaB = (('b' * 64) -join '')
$shaC = (('c' * 64) -join '')
@(
  'ts,file,job_id,bytes_processed,bytes_billed,elapsed_ms,cap_bytes,sha256',
  "2026-12-04T02:12:14.0000000+02:00,inline,fleetiq_pre,10485760,10485760,1,1073741824,$sha",
  "2026-12-04T03:14:54.0000000+02:00,sql/bench/select_month.sql,fleetiq_s1,3222504,10485760,1,33554432,$shaB",
  "2026-12-04T04:09:23.0000000+02:00,sql/_rendered/bench/arm_a.sql,fleetiq_s2,,,1,33554432,$shaC"
) | Set-Content -Path $sliceCsv -Encoding utf8NoBOM
@(
  'ts,file,job_id,bytes_processed,bytes_billed,elapsed_ms,cap_bytes,sha256',
  "2026-12-04T02:12:14.0000000+02:00,inline,fleetiq_pre,10485760,10485760,1,1073741824,$sha"
) | Set-Content -Path $noBenchCsv -Encoding utf8NoBOM
$sliceOk = Get-SliceCommittedMiB $sliceCsv
Show 'slice spend reads the bench rows'          $sliceOk.ok $true
Show 'slice spend excludes the pre-slice row'    ($sliceOk.mib -eq 42) $true
Show 'slice spend without a bench row refused'   (Get-SliceCommittedMiB $noBenchCsv).ok $false
$guardCsv = Join-Path $env:TEMP ("bench-guard-" + [guid]::NewGuid().ToString('N') + ".csv")
$guardFarCsv = Join-Path $env:TEMP ("bench-guardfar-" + [guid]::NewGuid().ToString('N') + ".csv")
@(
  'ts,file,job_id,bytes_processed,bytes_billed,elapsed_ms,cap_bytes,sha256',
  "2026-12-04T03:11:11.0000000+02:00,guard:information_schema,fleetiq_mtd_g,127026,20971520,0,104857600,$sha",
  "2026-12-04T03:11:21.3222757+02:00,sql/bench/select_month.sql,fleetiq_g1,3222504,10485760,1,33554432,$shaB",
  "2026-12-04T03:12:00.0000000+02:00,sql/_rendered/bench/arm_a.sql,fleetiq_g2,,,1,33554432,$shaC"
) | Set-Content -Path $guardCsv -Encoding utf8NoBOM
@(
  'ts,file,job_id,bytes_processed,bytes_billed,elapsed_ms,cap_bytes,sha256',
  "2026-12-04T03:11:11.0000000+02:00,guard:information_schema,fleetiq_mtd_g,127026,20971520,0,104857600,$sha",
  "2026-12-04T03:11:15.0000000+02:00,inline,fleetiq_between,100,100,1,1073741824,$shaB",
  "2026-12-04T03:11:21.3222757+02:00,sql/bench/select_month.sql,fleetiq_g1,3222504,10485760,1,33554432,$shaC"
) | Set-Content -Path $guardFarCsv -Encoding utf8NoBOM
$guardOk = Get-SliceCommittedMiB $guardCsv
Show 'slice spend includes its opening guard'     ($guardOk.ok -and $guardOk.mib -eq 62) $true
$guardFarOk = Get-SliceCommittedMiB $guardFarCsv
Show 'slice spend skips an earlier guard'         ($guardFarOk.ok -and $guardFarOk.mib -eq 10) $true
Remove-Item -Path $sliceCsv, $noBenchCsv, $guardCsv, $guardFarCsv -Force -ErrorAction SilentlyContinue

if ($script:fails -gt 0) { Write-Host "bench self-test FAIL ($script:fails)" -ForegroundColor Red; exit 1 }
Write-Host 'bench self-test OK'
exit 0
