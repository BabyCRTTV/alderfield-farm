param([Parameter(Mandatory = $true)][string]$Binary)

$defender = Get-MpComputerStatus -ErrorAction SilentlyContinue
if ($null -eq $defender -or !$defender.AntivirusEnabled) {
    Write-Warning 'Microsoft Defender Antivirus is unavailable on this runner. The executable was not scanned.'
    return
}

$platform = Join-Path $env:ProgramData 'Microsoft/Windows Defender/Platform'
$scanner = Get-ChildItem $platform -Directory | Sort-Object LastWriteTime -Descending |
    ForEach-Object { Join-Path $_.FullName 'MpCmdRun.exe' } |
    Where-Object { Test-Path $_ } | Select-Object -First 1
if (!$scanner) {
    $scanner = Join-Path $env:ProgramFiles 'Windows Defender/MpCmdRun.exe'
}

$exe = (Resolve-Path $Binary).Path
& $scanner -Scan -ScanType 3 -File $exe -DisableRemediation
if ($LASTEXITCODE -ne 0) {
    throw "Defender scan returned exit code $LASTEXITCODE."
}
Write-Output 'Microsoft Defender custom scan completed successfully for the Windows executable.'
