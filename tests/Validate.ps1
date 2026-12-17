$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$installer = Join-Path $root 'Install.ps1'
$engine = (Get-Process -Id $PID).Path

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "ASSERTION FAILED: $Message" }
}

function Invoke-DryRun {
    param([string[]]$Arguments)
    $log = Join-Path ([IO.Path]::GetTempPath()) ('AEGIS-val-{0}.log' -f [guid]::NewGuid().ToString('N'))
    $out = & $engine -NoLogo -NoProfile -ExecutionPolicy Bypass `
        -File $installer @Arguments -DryRun -NoColor -LogPath $log 2>&1 | Out-String
    $code = $LASTEXITCODE
    $logText = if (Test-Path -LiteralPath $log) { Get-Content -Raw -LiteralPath $log } else { '' }
    Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Output = $out; Log = $logText; ExitCode = $code }
}

Write-Host '1. Syntax, encoding, and repo files...'
$tokens = $null; $errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($installer, [ref]$tokens, [ref]$errors)
Assert-True ($errors.Count -eq 0) (($errors | ForEach-Object Message) -join '; ')

$bytes = [System.IO.File]::ReadAllBytes($installer)
$hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
Assert-True (-not $hasBom) 'Install.ps1 must not have a UTF-8 BOM (breaks irm | iex).'
$src = Get-Content -Raw -LiteralPath $installer
Assert-True ($src -notmatch '[^\x00-\x7F]') 'Install.ps1 must remain strictly 7-bit ASCII.'

foreach ($f in @('Install.bat', 'README.md', 'LICENSE')) {
    Assert-True (Test-Path -LiteralPath (Join-Path $root $f)) "$f is missing."
}
$wfFiles = Get-ChildItem -LiteralPath (Join-Path $root '.github\workflows') -Filter '*.yml'
Assert-True ($wfFiles.Count -ge 1) 'No workflow files found.'
foreach ($wf in $wfFiles) {
    $usesLines = @((Get-Content -LiteralPath $wf.FullName) | Where-Object { $_ -match '^\s+uses:' })
    foreach ($line in $usesLines) {
        Assert-True ($line -match '@[0-9a-f]{40}(\s+#.*)?$') "Workflow action not SHA-pinned in $($wf.Name): $line"
    }
}

Write-Host '2. -Help and -List...'
$helpOut = & $engine -NoLogo -NoProfile -ExecutionPolicy Bypass -File $installer -Help -NoColor 2>&1 | Out-String
Assert-True ($LASTEXITCODE -eq 0) "-Help exited with $LASTEXITCODE"
Assert-True ($helpOut -match 'USAGE') '-Help output missing USAGE section.'

$listOut = & $engine -NoLogo -NoProfile -ExecutionPolicy Bypass -File $installer -List -NoColor 2>&1 | Out-String
Assert-True ($LASTEXITCODE -eq 0) "-List exited with $LASTEXITCODE"
foreach ($req in @(
    'Microsoft.VCRedist.2005.x86', 'Microsoft.DotNet.DesktopRuntime.10',
    'Microsoft.DotNet.AspNetCore.10', 'Microsoft.DirectX', 'Microsoft.XNARedist',
    'CreativeTechnology.OpenAL', 'Nvidia.PhysX', 'Windows.DirectPlay',
    'M2Team.NanaZip', 'Microsoft.PowerShell', 'Amazon.Corretto.25.JDK', 'Windows.NetFx3'
)) {
    Assert-True ($listOut -match [regex]::Escape($req)) "Manifest missing $req."
}
foreach ($removed in @('Devolutions.UniGetUI', 'VideoLAN.VLC.Nightly', 'voidtools.Everything.Beta', 'Amazon.Corretto.8.JDK')) {
    Assert-True ($listOut -notmatch [regex]::Escape($removed)) "Removed package still in manifest: $removed"
}
$idMatches = [regex]::Matches($src, "New-Pkg\s+'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
Assert-True ($idMatches.Count -eq @($idMatches | Select-Object -Unique).Count) 'Duplicate package IDs in manifest.'

Write-Host '3. irm | iex scope simulation...'
$iexCmd = @'
$s = (Get-Content -Raw -LiteralPath '__PATH__').Replace('[switch]$Help,', '[switch]$Help = $true,')
Invoke-Expression $s
Write-Output "IEX_EXIT=$LASTEXITCODE"
'@.Replace('__PATH__', $installer.Replace("'", "''"))
$iexOut = & $engine -NoLogo -NoProfile -ExecutionPolicy Bypass -Command $iexCmd 2>&1 | Out-String
Assert-True ($LASTEXITCODE -eq 0 -and $iexOut -match 'IEX_EXIT=0') "irm | iex simulation failed: $iexOut"

Write-Host '4. Default stack dry run (-Unattended and -Unattend)...'
foreach ($flag in @('-Unattended', '-Unattend')) {
    $r = Invoke-DryRun -Arguments @($flag)
    Assert-True ($r.ExitCode -eq 0) "$flag dry run failed: $($r.Output)"
    Assert-True ($r.Output -match 'PLAN\s+40 items') "$flag did not plan 40 default items: $($r.Output)"
    Assert-True ($r.Log -notmatch 'Windows\.NetFx3') "$flag unexpectedly included NetFx3."
    Assert-True ($r.Log.IndexOf('Microsoft.VCRedist.2005.x86') -lt $r.Log.IndexOf('Microsoft.VCRedist.2005.x64')) `
        'VC++ 2005 x86 must precede x64.'
}

Write-Host '5. -Only, -Skip, and invalid group handling...'
$only = Invoke-DryRun -Arguments @('-Only', 'Legacy', '-Unattended')
Assert-True ($only.ExitCode -eq 0 -and $only.Output -match 'PLAN\s+1 items' -and $only.Log -match 'Windows\.NetFx3') `
    "-Only Legacy dry run failed: $($only.Output)"

$skip = Invoke-DryRun -Arguments @('-Skip', 'AspNet,Java', '-Unattended')
Assert-True ($skip.ExitCode -eq 0 -and $skip.Log -notmatch 'Microsoft\.DotNet\.AspNetCore' -and $skip.Log -notmatch 'Amazon\.Corretto\.25\.JDK') `
    "-Skip AspNet,Java dry run failed: $($skip.Output)"

$bad = Invoke-DryRun -Arguments @('-Only', 'Nope', '-Unattended')
Assert-True ($bad.ExitCode -eq 1 -and $bad.Output -match 'Valid groups:') `
    'Unknown group should fail with exit 1 and list valid groups.'

Write-Host '6. Redirected-stdin interactive dry run...'
$pipeLog = Join-Path ([IO.Path]::GetTempPath()) ('AEGIS-pipe-{0}.log' -f [guid]::NewGuid().ToString('N'))
$pipeOut = "`n" | & $engine -NoLogo -NoProfile -ExecutionPolicy Bypass `
    -File $installer -DryRun -NoColor -LogPath $pipeLog 2>&1 | Out-String
$pipeCode = $LASTEXITCODE
Remove-Item -LiteralPath $pipeLog -Force -ErrorAction SilentlyContinue
Assert-True ($pipeCode -eq 0 -and $pipeOut -match 'PLAN\s+40 items') "Interactive fallback dry run failed: $pipeOut"

Write-Host 'All validation checks passed.' -ForegroundColor Green
exit 0
