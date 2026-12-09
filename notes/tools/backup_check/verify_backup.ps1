# Suncomm O2 Pro backup checker. Put MD5SUMS.txt, verify_backup.ps1 and VERIFY_BACKUP.bat in the SAME folder as the
# backup .bin files (one copy of the backup), then double-click VERIFY_BACKUP.bat. Read-only: nothing is changed.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$list = Join-Path $here 'MD5SUMS.txt'
if (-not (Test-Path $list)) { Write-Host 'MD5SUMS.txt not found next to this script.' -ForegroundColor Red; exit 1 }
$ok = 0; $bad = 0; $missing = 0; $optional = @('nor_full_4MB.bin')
Write-Host "Checking backup in: $here`n"
foreach ($line in Get-Content $list) {
    if ($line -notmatch '^([0-9a-f]{32})\s+(\d+)\s+(.+)$') { continue }
    $md5 = $Matches[1]; $size = [int64]$Matches[2]; $name = $Matches[3].Trim()
    $path = Join-Path $here $name
    if (-not (Test-Path $path)) {
        if ($optional -contains $name) { Write-Host ("  (optional, not here) {0}" -f $name) -ForegroundColor DarkGray }
        else { Write-Host ("  MISSING  {0}" -f $name) -ForegroundColor Red; $missing++ }
        continue
    }
    $len = (Get-Item $path).Length
    $h = (Get-FileHash -Algorithm MD5 -Path $path).Hash.ToLower()
    if ($len -eq $size -and $h -eq $md5) { Write-Host ("  OK       {0}" -f $name) -ForegroundColor Green; $ok++ }
    else { Write-Host ("  BAD      {0}  (size {1}, md5 {2})" -f $name, $len, $h) -ForegroundColor Red; $bad++ }
}
Write-Host ''
if ($bad -eq 0 -and $missing -eq 0) { Write-Host ("RESULT: GOOD - {0} files checked, all identical to the original backup." -f $ok) -ForegroundColor Green }
else { Write-Host ("RESULT: PROBLEM - {0} OK, {1} BAD, {2} MISSING. Copy this folder again from a good copy." -f $ok, $bad, $missing) -ForegroundColor Red }
