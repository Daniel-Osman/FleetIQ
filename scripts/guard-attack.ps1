#requires -Version 7
<#
  guard-attack.ps1 — proves the spend guard refuses at the point where a payload job would be
  submitted, without touching BigQuery and without writing to the real ledger.

  It puts a `bq` shim first on PATH, so `scripts/bq.ps1` runs its real code path against scripted
  metadata. The shim logs every invocation, so "no target job was submitted" is read from the
  call log, not inferred from a missing ledger row.

  Each case asserts three things: the exit code, the number of payload calls (job ids of the form
  `fleetiq_yyyy...`, never the `fleetiq_mtd_*` guard id), and the row count in a throwaway ledger.
  A case may also assert the bytes the payload was capped with, or the number of data rows the
  client printed - the shim truncates its query output at `--max_rows` (default 100), the same
  silent limit the real client applies, so a case that expects 150 rows fails if the flag is gone.

  Usage: ./scripts/guard-attack.ps1 [-BqPath <copy of bq.ps1>]
    -BqPath proves a case can go red: aim it at a copy of bq.ps1 with the flag removed.
#>
[CmdletBinding()]
param(
  [string]$BqPath = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$bq = if ($BqPath) { (Resolve-Path $BqPath).Path } else { Join-Path $PSScriptRoot 'bq.ps1' }

$shimDir = Join-Path ([IO.Path]::GetTempPath()) ("fleetiq_shim_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $shimDir | Out-Null

# The shim is PowerShell on both hosts, so it can echo the job id it was asked about and emit a
# response that either matches or deliberately does not. A .cmd forwarder is written for Windows.
$shimBody = @'
$line = ($args -join " ")
Add-Content -Path $env:FLEETIQ_SHIM_LOG -Value $line
$verb = "$($args[0])"
if ($verb -eq "query") {
  if ($env:FLEETIQ_SHIM_MODE -eq "fail") { [Console]::Error.WriteLine("Error in query string: shim failure"); exit 1 }
  # The real client truncates its output at --max_rows, default 100, silently. The shim does the
  # same so a case that asserts a row count fails when the flag is missing, not only when the
  # flag's text is absent from the call log.
  $max = 100
  foreach ($a in $args) { if ("$a" -match '^--max_rows=([0-9]+)$') { $max = [int]$Matches[1] } }
  $outFile = $env:FLEETIQ_SHIM_QUERY_OUT
  if ($env:FLEETIQ_SHIM_PAYLOAD_OUT -and (($args -join ' ') -match '--format=csv')) { $outFile = $env:FLEETIQ_SHIM_PAYLOAD_OUT }
  $text = Get-Content -Raw $outFile
  $lines = @($text -split "\r?\n" | Where-Object { $_ -ne '' })
  if ($lines.Count -gt 1) {
    $kept = @($lines[0]) + @($lines | Select-Object -Skip 1 | Select-Object -First $max)
    ($kept -join "`n")
  } else { $text }
  exit 0
}
if ($verb -eq "show") {
  $jid = ""
  for ($i = 0; $i -lt $args.Count - 1; $i++) { if ("$($args[$i])" -eq "-j") { $jid = "$($args[$i + 1])" } }
  $t = Get-Content -Raw $env:FLEETIQ_SHIM_SHOW_OUT
  $t = $t.Replace("__JOB__", $jid)
  $t
  exit 0
}
exit 2
'@
Set-Content -Path (Join-Path $shimDir 'bq.ps1') -Value $shimBody -NoNewline
$fwd = '@powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0bq.ps1" %*'
Set-Content -Path (Join-Path $shimDir 'bq.cmd') -Value $fwd -NoNewline
$posix = @'
#!/usr/bin/env bash
exec pwsh -NoProfile -File "$(dirname "$0")/bq.ps1" "$@"
'@
Set-Content -Path (Join-Path $shimDir 'bq') -Value $posix -NoNewline

$oldPath = $env:PATH
$env:PATH = $shimDir + [IO.Path]::PathSeparator + $oldPath

$resolved = Get-Command bq -ErrorAction SilentlyContinue
if (-not $resolved -or -not ("$($resolved.Source)" -like "$shimDir*")) {
  Write-Host "harness FAIL — bq did not resolve to the shim (got '$($resolved.Source)')" -ForegroundColor Red
  $env:PATH = $oldPath
  exit 2
}
Write-Host "harness: bq resolves to $($resolved.Source)" -ForegroundColor DarkGray

$fails = 0
function Case([string]$name, [string]$queryOut, [string]$showOut, [string]$mode, [int]$expectExit, [int]$expectPayload, [int]$expectRows, [hashtable]$capParams = @{}, [string]$expectMaxBilled = '', [int]$expectOutRows = 0, [string]$payloadOut = '') {
  if ($capParams.Count -eq 0) { $capParams = @{ MaxGiB = 1 } }
  $dir = Join-Path $shimDir ("case_" + [guid]::NewGuid().ToString('N').Substring(0, 6))
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $q = Join-Path $dir 'query.json'; Set-Content -Path $q -Value $queryOut -NoNewline
  $s = Join-Path $dir 'show.json';  Set-Content -Path $s -Value $showOut -NoNewline
  $logFile = Join-Path $dir 'calls.log'; Set-Content -Path $logFile -Value ''
  $ledger = Join-Path $dir 'run-log.csv'
  $env:FLEETIQ_SHIM_LOG = $logFile
  $env:FLEETIQ_SHIM_QUERY_OUT = $q
  $env:FLEETIQ_SHIM_SHOW_OUT = $s
  $env:FLEETIQ_SHIM_MODE = $mode
  $env:FLEETIQ_SHIM_PAYLOAD_OUT = ''
  if ($payloadOut -ne '') {
    $p = Join-Path $dir 'payload.csv'; Set-Content -Path $p -Value $payloadOut -NoNewline
    $env:FLEETIQ_SHIM_PAYLOAD_OUT = $p
  }

  $result = & $bq q 'SELECT 1 AS ok' @capParams -LogPath $ledger 2>&1
  $code = $LASTEXITCODE
  $calls = @(Get-Content $logFile -ErrorAction SilentlyContinue)
  $payload = @($calls | Where-Object { "$_" -match '--job_id=fleetiq_20' }).Count
  $rows = if (Test-Path $ledger) { @(Import-Csv $ledger).Count } else { 0 }
  # The client prints a header line plus one line per returned row; the shim truncates at
  # --max_rows exactly as the real client does, so this count is the row cap under test. Native
  # output through the .cmd forwarder can arrive as one multi-line string, so split it back.
  $outText = (@($result) | ForEach-Object { "$_" }) -join "`n"
  $outLines = @($outText -split "\r?\n" | Where-Object { $_ -ne '' })
  $outRows = if ($outLines.Count -gt 0) { $outLines.Count - 1 } else { 0 }

  $capOk = $true
  if ($expectMaxBilled -ne '') {
    $capOk = @($calls | Where-Object { "$_" -match ("--maximum_bytes_billed=" + [regex]::Escape($expectMaxBilled)) }).Count -ge 1
  }
  $rowsOk = ($expectOutRows -eq 0) -or ($outRows -eq $expectOutRows)
  $ok = ($code -eq $expectExit) -and ($payload -eq $expectPayload) -and ($rows -eq $expectRows) -and $capOk -and $rowsOk
  if ($ok) {
    $capNote = if ($expectMaxBilled -ne '') { ", max-billed $expectMaxBilled" } else { '' }
    $rowNote = if ($expectOutRows -ne 0) { ", output rows $outRows" } else { '' }
    Write-Host ("attack {0} -> exit {1}, payload calls {2}, ledger rows {3}{4}{5} OK" -f $name, $code, $payload, $rows, $capNote, $rowNote)
  } else {
    $rowNote = if ($expectOutRows -ne 0) { " output rows $outRows (want $expectOutRows)," } else { '' }
    Write-Host ("attack {0} -> exit {1} (want {2}), payload calls {3} (want {4}), ledger rows {5} (want {6}),{7} max-billed matched {8} (want {9}) FAIL" -f $name, $code, $expectExit, $payload, $expectPayload, $rows, $expectRows, $rowNote, $capOk, ($expectMaxBilled -ne '')) -ForegroundColor Red
    $script:fails++
  }
}

$goodShow = '{"jobReference":{"projectId":"fleetiq-analytics-2026","jobId":"__JOB__"},"status":{"state":"DONE"},"statistics":{"query":{"totalBytesBilled":"20971520"}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'
$noStats = '{"jobReference":{"projectId":"fleetiq-analytics-2026","jobId":"__JOB__"},"status":{"state":"DONE"},"statistics":{"query":{}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'

# 1 — metadata is not valid JSON
Case 'malformed-metadata'   'not json at all'                                                                   $goodShow 'ok'   2 0 1
# 2 — metadata is a truncated array
Case 'truncated-metadata'   '[{"used":"209237049344"'                                                            $goodShow 'ok'   2 0 1
# 3 — the guard query's own billed bytes are unknown
Case 'unknown-fee'          '[{"used":"1073741824"}]'                                                            $noStats  'ok'   2 0 1
# 4 — metadata already reports 260 GiB
Case 'over-budget'          '[{"used":"279172874240"}]'                                                          $goodShow 'ok'   2 0 1
# 5 — the fee alone crosses the line: 248 GiB + 1 GiB cap fits, plus a 1 GiB fee does not
$feeCross = '{"jobReference":{"projectId":"fleetiq-analytics-2026","jobId":"__JOB__"},"status":{"state":"DONE"},"statistics":{"query":{"totalBytesBilled":"1073741825"}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'
Case 'fee-crosses-ceiling'  '[{"used":"266287972352"}]'                        $feeCross 'ok' 2 0 1
# 6 — the response names another project
$otherProj = '{"jobReference":{"projectId":"someone-elses-project","jobId":"__JOB__"},"status":{"state":"DONE"},"statistics":{"query":{"totalBytesBilled":"20971520"}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'
Case 'other-project-fee'    '[{"used":"1073741824"}]'                           $otherProj 'ok' 2 0 1
# 7 — the response names a job that is still RUNNING
$running = '{"jobReference":{"projectId":"fleetiq-analytics-2026","jobId":"__JOB__"},"status":{"state":"RUNNING"},"statistics":{"query":{"totalBytesBilled":"20971520"}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'
Case 'running-job-fee'      '[{"used":"1073741824"}]'                           $running 'ok' 2 0 1
# 8 — the response names a different job id
$otherJob = '{"jobReference":{"projectId":"fleetiq-analytics-2026","jobId":"fleetiq_mtd_someoneelse"},"status":{"state":"DONE"},"statistics":{"query":{"totalBytesBilled":"20971520"}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'
Case 'other-job-fee'        '[{"used":"1073741824"}]'                           $otherJob 'ok' 2 0 1
# 9 — DONE, but no billed byte count
$nullBill = '{"jobReference":{"projectId":"fleetiq-analytics-2026","jobId":"__JOB__"},"status":{"state":"DONE"},"statistics":{"query":{"totalBytesBilled":null}},"configuration":{"query":{"maximumBytesBilled":"1073741824"}}}'
Case 'null-billed-fee'      '[{"used":"1073741824"}]'                           $nullBill 'ok' 2 0 1
# 10 — the metadata query itself fails: a non-zero exit refuses before any payload call
Case 'metadata-query-failed' '[]'                                              $goodShow 'fail' 2 0 1
# 11 — clean metadata: the payload job is submitted exactly once
Case 'clean'                '[{"used":"1073741824"}]'                           $goodShow 'ok' 0 1 2
# 12 - a fractional GiB cap is honoured exactly: 0.0625 GiB = 67,108,864 B, never 0
Case 'fractional-cap-exact' '[{"used":"1073741824"}]' $goodShow 'ok' 0 1 2 @{ MaxGiB = 0.0625 } '67108864'
# 13 - a positive cap that floors below one byte is refused, not silently zeroed
Case 'cap-below-one-byte'   '[{"used":"1073741824"}]' $goodShow 'ok' 2 0 0 @{ MaxGiB = 0.0000000001 }
# 14 - a fractional cap that would cross the ceiling refuses before submission; a silent 0 would pass
Case 'fractional-cap-crosses' '[{"used":"268347375617"}]' $goodShow 'ok' 2 0 1 @{ MaxGiB = 0.0625 }
# 15 - a 150-row result comes back whole: `bq query` prints 100 rows unless --max_rows is passed,
# silently. The shim truncates at the flag exactly as the real client does, so removing the flag
# turns this case red (run this file with -BqPath against a copy stripped of the flag).
$rows150 = @('n') + @(1..150 | ForEach-Object { "$_" })
Case 'rows-150' '[{"used":"1073741824"}]' $goodShow 'ok' 0 1 2 @{} '' 150 ($rows150 -join "`n")

$env:PATH = $oldPath
Remove-Item Env:FLEETIQ_SHIM_LOG, Env:FLEETIQ_SHIM_QUERY_OUT, Env:FLEETIQ_SHIM_SHOW_OUT, Env:FLEETIQ_SHIM_MODE, Env:FLEETIQ_SHIM_PAYLOAD_OUT -ErrorAction SilentlyContinue

if ($fails -gt 0) { Write-Host "guard attack FAIL ($fails)" -ForegroundColor Red; exit 1 }
Write-Host 'guard attack OK — refusals happen before submission, and the fee changes the decision'
exit 0
