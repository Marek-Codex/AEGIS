#requires -Version 5.1
<#
.SYNOPSIS
    AEGIS - Automated Essentials for Gaming Installation System.

.DESCRIPTION
    Installs the gaming runtimes and prerequisites Windows games expect via
    WinGet and Windows optional features. No binaries in git, no registry
    tweaks, no bloat.

        irm https://raw.githubusercontent.com/Marek-Codex/AEGIS/main/Install.ps1 | iex
#>

[CmdletBinding()]
param(
    [Alias('Unattend')]
    [switch]$Unattended,

    [string[]]$Only = @(),
    [string[]]$Skip = @(),

    [switch]$Force,
    [switch]$DryRun,
    [switch]$NoColor,
    [switch]$List,
    [switch]$Help,

    [string]$LogPath = (Join-Path $env:TEMP (
        'AEGIS-{0}-{1:yyyyMMdd-HHmmss}-{2}.log' -f $env:COMPUTERNAME, (Get-Date), $PID
    )),

    [Parameter(DontShow = $true)]
    [switch]$Elevated
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:AegisVersion = '0.4.0'
$script:AegisSourceUrl = 'https://raw.githubusercontent.com/Marek-Codex/AEGIS/main/Install.ps1'
$script:AegisBoundParameters = @{} + $PSBoundParameters
$script:RunningFromFile = -not [string]::IsNullOrWhiteSpace($PSCommandPath)
$script:AegisIsWindows = $env:OS -eq 'Windows_NT'
$script:LogPath = $LogPath
$script:AegisForce = [bool]$Force
$script:RebootRequired = $false
$script:Results = New-Object System.Collections.Generic.List[object]

$supportsVT = $false
try { $supportsVT = [bool]$Host.UI.SupportsVirtualTerminal } catch { }
$script:UseColor = -not $NoColor -and -not [Console]::IsOutputRedirected -and $supportsVT
$script:UseUnicode = $script:UseColor

if ($script:AegisIsWindows) {
    try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
}

$e = [char]27
$script:Theme = @{
    Accent  = "$e[38;2;60;160;255m"
    Purple  = "$e[38;2;160;60;255m"
    Text    = "$e[38;2;231;237;245m"
    Muted   = "$e[38;2;142;154;170m"
    Success = "$e[38;2;78;214;167m"
    Warning = "$e[38;2;240;179;90m"
    Failure = "$e[38;2;240;93;104m"
    Reset   = "$e[0m"
}

function Write-AegisLog {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR', 'SUCCESS')][string]$Level = 'INFO'
    )

    $parent = Split-Path -Parent $script:LogPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $line = '[{0:yyyy-MM-dd HH:mm:ss}] [{1}] {2}' -f (Get-Date), $Level, $Message
    Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
}

function Write-Aegis {
    param(
        [string]$Message = '',
        [ValidateSet('Normal', 'Muted', 'Accent', 'Purple', 'Success', 'Warning', 'Failure')]
        [string]$Style = 'Normal',
        [switch]$NoNewline,
        [switch]$SkipLog
    )

    $key = if ($Style -eq 'Normal') { 'Text' } else { $Style }
    $out = if ($script:UseColor) { '{0}{1}{2}' -f $script:Theme[$key], $Message, $script:Theme.Reset } else { $Message }
    if ($NoNewline) { Write-Host $out -NoNewline } else { Write-Host $out }

    if (-not $SkipLog -and $Message) {
        $level = switch ($Style) {
            'Warning' { 'WARN' }
            'Failure' { 'ERROR' }
            'Success' { 'SUCCESS' }
            default   { 'INFO' }
        }
        Write-AegisLog -Message $Message -Level $level
    }
}

function Get-Glyph {
    param([string]$Name)

    if ($script:UseUnicode) {
        switch ($Name) {
            'Cursor'  { return [string][char]0x25B8 }
            'Ok'      { return [string][char]0x2713 }
            'Fail'    { return [string][char]0x2717 }
            'Pending' { return [string][char]0x2022 }
            'Rule'    { return [string][char]0x2501 }
        }
    }
    switch ($Name) {
        'Cursor'  { return '>' }
        'Ok'      { return '+' }
        'Fail'    { return 'x' }
        'Pending' { return '.' }
        'Rule'    { return '=' }
    }
}

function Get-NativeArchitecture {
    if ($env:PROCESSOR_ARCHITEW6432) { return $env:PROCESSOR_ARCHITEW6432 }
    return $env:PROCESSOR_ARCHITECTURE
}

function Show-Banner {
    $arch = if ([Environment]::Is64BitOperatingSystem) { '64-bit' } else { '32-bit' }
    $rule = (Get-Glyph Rule) * 60
    $logo = @'
.s5SSSs.  .s5SSSs.  .s5SSSs.  s.  .s5SSSs.
      SS.       SS.       SS. SS.       SS.
sS    S%S sS    `:; sS    `:; S%S sS    `:;
SS    S%S SS        SS        S%S SS
SSSs. S%S SSSs.     SS        S%S `:;;;;.
SS    S%S SS        SS        S%S       ;;.
SS    `:; SS        SS   ``:; `:;       `:;
SS    ;,. SS    ;,. SS    ;,. ;,. .,;   ;,.
:;    ;:' `:;;;;;:' `:;;;;;:' ;:' `:;;;;;:'
'@

    Write-Host ''
    foreach ($line in ($logo -split "`r?`n")) {
        if ($script:UseColor) {
            $colored = $line -replace '([\.,;:`])', ($script:Theme.Muted + '$1' + $script:Theme.Accent)
            Write-Host ($script:Theme.Accent + $colored + $script:Theme.Reset)
        }
        else {
            Write-Host $line
        }
    }
    Write-Host ''
    Write-Aegis ('  AEGIS v{0}  |  Windows Gaming Runtimes  |  PowerShell {1} ({2})' -f `
        $script:AegisVersion, $PSVersionTable.PSVersion, $arch) -Style Purple -SkipLog
    Write-Aegis ('  {0}' -f $rule) -Style Accent -SkipLog
    Write-Host ''
}

function Show-AegisHelp {
    @'
AEGIS - Automated Essentials for Gaming Installation System

USAGE
  .\Install.ps1                              Interactive toggle menu
  .\Install.ps1 -Unattended                  Install default stack, no prompts
  .\Install.ps1 -DryRun -Unattended          Preview default stack without changes
  .\Install.ps1 -Only VC++,DotNet,Gaming     Install only specific groups
  .\Install.ps1 -Skip AspNet,Java            Install defaults except listed groups
  .\Install.ps1 -List                        Show all groups and package IDs

GROUPS
  VC++      VC++ Runtimes (2005-2015+, x86 + 64-bit)         [default: on]
  DotNet    .NET Desktop Runtimes (3.1 through 10)           [default: on]
  AspNet    ASP.NET Core Runtimes (2.1 through 10)           [default: on]
  Gaming    DirectX, XNA, OpenAL, PhysX, DirectPlay, WebView2 [default: on]
  Extras    NanaZip and PowerShell 7                         [default: on]
  Java      Amazon Corretto 25 JDK                           [default: on]
  Legacy    .NET Framework 3.5 Windows feature (2.0 & 3.0)   [default: off]

OPTIONS
  -Unattended (-Unattend)   Skip prompts and exit automatically when done.
  -Only <groups>            Only include these groups (comma-separated).
  -Skip <groups>            Exclude these groups (comma-separated).
  -Force                    Pass --force to WinGet to reinstall present packages.
  -DryRun                   Preview what would run without changing Windows.
  -LogPath <path>           Write log to a custom path instead of %TEMP%.
  -NoColor                  Disable ANSI colors and Unicode glyphs.
  -List                     Print the package manifest and exit.
  -Help                     Show this help message and exit.

EXIT CODES
  0  Success (or UAC prompt cancelled before any changes)
  1  Fatal bootstrap or argument error
  2  One or more packages failed, or elevated window was closed early
'@ | Write-Host
}

$script:AegisGroups = @(
    [pscustomobject]@{ Key = 'VC++';   Default = $true;  Label = 'VC++ Runtimes';      Hint = '2005-2015+ (x86 + 64-bit)' }
    [pscustomobject]@{ Key = 'DotNet'; Default = $true;  Label = '.NET Desktop';       Hint = '3.1 through 10' }
    [pscustomobject]@{ Key = 'AspNet'; Default = $true;  Label = 'ASP.NET Core';       Hint = '2.1 through 10' }
    [pscustomobject]@{ Key = 'Gaming'; Default = $true;  Label = 'Gaming Extras';      Hint = 'DirectX, XNA, OpenAL, PhysX, DirectPlay, WebView2' }
    [pscustomobject]@{ Key = 'Extras'; Default = $true;  Label = 'Essentials';         Hint = 'NanaZip and PowerShell 7' }
    [pscustomobject]@{ Key = 'Java';   Default = $true;  Label = 'Java (Corretto 25)'; Hint = 'Modern JDK for Minecraft and Java apps' }
    [pscustomobject]@{ Key = 'Legacy'; Default = $false; Label = '.NET Framework 3.5'; Hint = 'Legacy Windows feature (includes 2.0 and 3.0)' }
)

function New-Pkg {
    param(
        [string]$Id,
        [string]$Name,
        [string]$Group,
        [ValidateSet('WinGet', 'WindowsFeature')][string]$Kind = 'WinGet',
        [string]$FeatureName = '',
        [ValidateSet('Any', 'x64', 'arm64')][string]$Arch = 'Any'
    )
    [pscustomobject]@{
        Id          = $Id
        Name        = $Name
        Group       = $Group
        Kind        = $Kind
        FeatureName = $FeatureName
        Arch        = $Arch
    }
}

function Get-AegisManifest {
    # Ordered intentionally: x86 precedes x64 for VC++ and .NET to avoid WinGet identity conflicts.
    @(
        New-Pkg 'Microsoft.VCRedist.2005.x86'   'Visual C++ 2005 (x86)'         'VC++'
        New-Pkg 'Microsoft.VCRedist.2005.x64'   'Visual C++ 2005 (x64)'         'VC++' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.VCRedist.2008.x86'   'Visual C++ 2008 (x86)'         'VC++'
        New-Pkg 'Microsoft.VCRedist.2008.x64'   'Visual C++ 2008 (x64)'         'VC++' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.VCRedist.2010.x86'   'Visual C++ 2010 (x86)'         'VC++'
        New-Pkg 'Microsoft.VCRedist.2010.x64'   'Visual C++ 2010 (x64)'         'VC++' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.VCRedist.2012.x86'   'Visual C++ 2012 (x86)'         'VC++'
        New-Pkg 'Microsoft.VCRedist.2012.x64'   'Visual C++ 2012 (x64)'         'VC++' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.VCRedist.2013.x86'   'Visual C++ 2013 (x86)'         'VC++'
        New-Pkg 'Microsoft.VCRedist.2013.x64'   'Visual C++ 2013 (x64)'         'VC++' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.VCRedist.2015+.x86'  'Visual C++ v14 (x86)'          'VC++'
        New-Pkg 'Microsoft.VCRedist.2015+.x64'  'Visual C++ v14 (x64)'          'VC++' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.VCRedist.2015+.arm64' 'Visual C++ v14 (Arm64)'       'VC++' 'WinGet' '' 'arm64'

        New-Pkg 'Microsoft.DotNet.DesktopRuntime.3_1'     '.NET Desktop 3.1'         'DotNet'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.5'       '.NET Desktop 5'           'DotNet'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.6.x86'   '.NET Desktop 6 (x86)'     'DotNet'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.6'       '.NET Desktop 6 (x64)'     'DotNet' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.7.x86'   '.NET Desktop 7 (x86)'     'DotNet'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.7'       '.NET Desktop 7 (x64)'     'DotNet' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.8.x86'   '.NET Desktop 8 (x86)'     'DotNet'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.8'       '.NET Desktop 8 (x64)'     'DotNet' 'WinGet' '' 'x64'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.8.arm64' '.NET Desktop 8 (Arm64)'   'DotNet' 'WinGet' '' 'arm64'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.9'       '.NET Desktop 9'           'DotNet'
        New-Pkg 'Microsoft.DotNet.DesktopRuntime.10'      '.NET Desktop 10'          'DotNet'

        New-Pkg 'Microsoft.DotNet.AspNetCore.2_1' 'ASP.NET Core 2.1' 'AspNet'
        New-Pkg 'Microsoft.DotNet.AspNetCore.3_1' 'ASP.NET Core 3.1' 'AspNet'
        New-Pkg 'Microsoft.DotNet.AspNetCore.5'   'ASP.NET Core 5'   'AspNet'
        New-Pkg 'Microsoft.DotNet.AspNetCore.6'   'ASP.NET Core 6'   'AspNet'
        New-Pkg 'Microsoft.DotNet.AspNetCore.7'   'ASP.NET Core 7'   'AspNet'
        New-Pkg 'Microsoft.DotNet.AspNetCore.8'   'ASP.NET Core 8'   'AspNet'
        New-Pkg 'Microsoft.DotNet.AspNetCore.9'   'ASP.NET Core 9'   'AspNet'
        New-Pkg 'Microsoft.DotNet.AspNetCore.10'  'ASP.NET Core 10'  'AspNet'

        New-Pkg 'Microsoft.DirectX'             'DirectX End-User Runtime'     'Gaming'
        New-Pkg 'Microsoft.XNARedist'           'XNA Framework Redistributable' 'Gaming'
        New-Pkg 'CreativeTechnology.OpenAL'     'OpenAL'                       'Gaming'
        New-Pkg 'Microsoft.EdgeWebView2Runtime' 'Edge WebView2 Runtime'        'Gaming'
        New-Pkg 'Nvidia.PhysX'                  'NVIDIA PhysX'                 'Gaming' 'WinGet' '' 'x64'
        New-Pkg 'Nvidia.PhysXLegacy'            'NVIDIA PhysX Legacy'          'Gaming' 'WinGet' '' 'x64'
        New-Pkg 'Windows.DirectPlay'            'DirectPlay'                   'Gaming' 'WindowsFeature' 'DirectPlay'

        New-Pkg 'M2Team.NanaZip'       'NanaZip'      'Extras'
        New-Pkg 'Microsoft.PowerShell' 'PowerShell 7' 'Extras'

        New-Pkg 'Amazon.Corretto.25.JDK' 'Amazon Corretto 25 JDK' 'Java'

        New-Pkg 'Windows.NetFx3' '.NET Framework 3.5 (includes 2.0 and 3.0)' 'Legacy' 'WindowsFeature' 'NetFx3'
    )
}

function Test-PackageArchitecture {
    param([object]$Package)

    $arch = Get-NativeArchitecture
    switch ($Package.Arch) {
        'x64'   { return $arch -in @('AMD64', 'ARM64') }
        'arm64' { return $arch -eq 'ARM64' }
        default { return $true }
    }
}

function Split-GroupList {
    param([string[]]$Values)

    $validKeys = @($script:AegisGroups | ForEach-Object { $_.Key })
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($raw in @($Values)) {
        foreach ($token in ("$raw" -split ',')) {
            $trimmed = $token.Trim()
            if (-not $trimmed) { continue }
            $match = $validKeys | Where-Object { $_ -ieq $trimmed } | Select-Object -First 1
            if (-not $match) {
                throw ("Unknown group '{0}'. Valid groups: {1}" -f $trimmed, ($validKeys -join ', '))
            }
            if (-not $result.Contains($match)) { $result.Add($match) }
        }
    }
    return $result.ToArray()
}

function Resolve-SelectedGroups {
    param(
        [string[]]$OnlyGroups,
        [string[]]$SkipGroups
    )

    $onlyList = @(Split-GroupList -Values $OnlyGroups)
    $skipList = @(Split-GroupList -Values $SkipGroups)

    $base = if ($onlyList.Count -gt 0) {
        $onlyList
    }
    else {
        @($script:AegisGroups | Where-Object { $_.Default } | ForEach-Object { $_.Key })
    }

    return @($base | Where-Object { $skipList -notcontains $_ })
}

function Get-SelectedPackages {
    param(
        [object[]]$Manifest,
        [string[]]$Groups
    )

    return @($Manifest | Where-Object {
        ($Groups -contains $_.Group) -and (Test-PackageArchitecture -Package $_)
    })
}

function Disable-QuickEdit {
    if (-not $script:AegisIsWindows -or [Console]::IsInputRedirected) { return }
    $sig = @'
using System;
using System.Runtime.InteropServices;
public static class AegisConsole {
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr GetStdHandle(int nStdHandle);
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
}
'@
    try {
        Add-Type -TypeDefinition $sig -Language CSharp -ErrorAction SilentlyContinue
        $handle = [AegisConsole]::GetStdHandle(-10)
        $mode = [uint32]0
        if ([AegisConsole]::GetConsoleMode($handle, [ref]$mode)) {
            [void][AegisConsole]::SetConsoleMode($handle, ($mode -band (-bnot [uint32]0x0040)))
        }
    }
    catch { }
}

function Test-InteractiveConsole {
    try {
        return -not [Console]::IsInputRedirected -and
               -not [Console]::IsOutputRedirected -and
               [Console]::WindowWidth -ge 40
    }
    catch { return $false }
}

function Show-ToggleMenu {
    param(
        [object[]]$Manifest,
        [string[]]$InitialGroups
    )

    $counts = @{}
    foreach ($g in $script:AegisGroups) {
        $counts[$g.Key] = @($Manifest | Where-Object { $_.Group -eq $g.Key -and (Test-PackageArchitecture -Package $_) }).Count
    }

    $enabled = @{}
    foreach ($g in $script:AegisGroups) {
        $enabled[$g.Key] = $InitialGroups -contains $g.Key
    }

    if (-not (Test-InteractiveConsole)) {
        Show-Banner
        Write-Aegis '  SELECT GROUPS TO INSTALL' -Style Accent -SkipLog
        for ($i = 0; $i -lt $script:AegisGroups.Count; $i++) {
            $g = $script:AegisGroups[$i]
            $mark = if ($enabled[$g.Key]) { 'x' } else { ' ' }
            Write-Aegis ('  [{0}] {1}. {2,-20} {3,2} pkgs  {4}' -f $mark, ($i + 1), $g.Label, $counts[$g.Key], $g.Hint) -SkipLog
        }
        Write-Host ''
        $answer = Read-Host 'Toggle numbers (comma-separated), or Enter to install (0 to quit)'
        if ($answer.Trim() -eq '0') { return $null }
        if (-not [string]::IsNullOrWhiteSpace($answer)) {
            foreach ($tok in ($answer -split ',')) {
                $n = 0
                if (-not [int]::TryParse($tok.Trim(), [ref]$n) -or $n -lt 1 -or $n -gt $script:AegisGroups.Count) {
                    throw "Invalid selection: $tok"
                }
                $key = $script:AegisGroups[$n - 1].Key
                $enabled[$key] = -not $enabled[$key]
            }
        }
        $chosen = @($script:AegisGroups | Where-Object { $enabled[$_.Key] } | ForEach-Object { $_.Key })
        if ($chosen.Count -eq 0) { throw 'No groups were selected.' }
        return ,$chosen
    }

    $pos = 0
    $totalRows = $script:AegisGroups.Count + 1
    $notice = ''
    try {
        [Console]::CursorVisible = $false
        while ($true) {
            try { [Console]::Clear() } catch { }
            Show-Banner
            if ($DryRun) {
                Write-Aegis '  DRY RUN  |  NOTHING WILL BE INSTALLED' -Style Warning -SkipLog
                Write-Host ''
            }

            $totalPkgs = 0
            foreach ($g in $script:AegisGroups) {
                if ($enabled[$g.Key]) { $totalPkgs += $counts[$g.Key] }
            }
            Write-Aegis ('  TOGGLE COMPONENTS  ({0} packages selected)' -f $totalPkgs) -Style Accent -SkipLog
            Write-Host ''

            for ($i = 0; $i -lt $script:AegisGroups.Count; $i++) {
                $g = $script:AegisGroups[$i]
                $active = $i -eq $pos
                $cursor = if ($active) { Get-Glyph Cursor } else { ' ' }
                $box = if ($enabled[$g.Key]) { '[x]' } else { '[ ]' }
                $style = if ($active) { 'Purple' } elseif ($enabled[$g.Key]) { 'Normal' } else { 'Muted' }
                Write-Aegis ('  {0} {1} {2}  {3,-20} {4,2} pkgs  {5}' -f `
                    $cursor, $box, ($i + 1), $g.Label, $counts[$g.Key], $g.Hint) -Style $style -SkipLog
            }

            Write-Host ''
            $forceActive = $pos -eq $script:AegisGroups.Count
            $forceCursor = if ($forceActive) { Get-Glyph Cursor } else { ' ' }
            $forceBox = if ($script:AegisForce) { '[x]' } else { '[ ]' }
            $forceStyle = if ($forceActive) { 'Purple' } elseif ($script:AegisForce) { 'Warning' } else { 'Muted' }
            Write-Aegis ('  {0} {1} F  {2,-20}          {3}' -f `
                $forceCursor, $forceBox, 'Force reinstall', 'Pass --force to WinGet for present packages') -Style $forceStyle -SkipLog

            Write-Host ''
            if ($notice) {
                Write-Aegis ('  {0}' -f $notice) -Style Warning -SkipLog
                $notice = ''
            }
            Write-Aegis '  UP/DOWN Move   SPACE Toggle   1-7 Group   F Force   A All   N None   ENTER Install   ESC Quit' -Style Muted -SkipLog

            $key = [Console]::ReadKey($true)
            if ([char]::IsDigit($key.KeyChar)) {
                $d = [int]::Parse([string]$key.KeyChar)
                if ($d -ge 1 -and $d -le $script:AegisGroups.Count) {
                    $k = $script:AegisGroups[$d - 1].Key
                    $enabled[$k] = -not $enabled[$k]
                    continue
                }
            }

            switch ($key.Key) {
                { $_ -in 'UpArrow', 'W' }   { $pos = ($pos - 1 + $totalRows) % $totalRows }
                { $_ -in 'DownArrow', 'S' } { $pos = ($pos + 1) % $totalRows }
                'Spacebar' {
                    if ($pos -lt $script:AegisGroups.Count) {
                        $k = $script:AegisGroups[$pos].Key
                        $enabled[$k] = -not $enabled[$k]
                    }
                    else {
                        $script:AegisForce = -not $script:AegisForce
                    }
                }
                'F' { $script:AegisForce = -not $script:AegisForce }
                'A' { foreach ($g in $script:AegisGroups) { $enabled[$g.Key] = $true } }
                'N' { foreach ($g in $script:AegisGroups) { $enabled[$g.Key] = $false } }
                'Enter' {
                    $chosen = @($script:AegisGroups | Where-Object { $enabled[$_.Key] } | ForEach-Object { $_.Key })
                    if ($chosen.Count -gt 0) { return ,$chosen }
                    $notice = 'Select at least one group before installing.'
                }
                { $_ -in 'Escape', 'Q', 'D0', 'NumPad0' } { return $null }
            }
        }
    }
    finally {
        [Console]::CursorVisible = $true
    }
}

function Test-WinGet {
    try {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { return $false }
        $out = & winget --version 2>&1 | Out-String
        return $LASTEXITCODE -eq 0 -and $out.Trim() -match '^v?\d+\.\d+'
    }
    catch { return $false }
}

function Assert-ReleaseAssetHash {
    param([object]$Asset, [string]$Path)

    if (-not $Asset.PSObject.Properties['digest'] -or -not $Asset.digest) { return }
    if ($Asset.digest -notmatch '^sha256:([0-9a-fA-F]{64})$') { return }
    $expected = $Matches[1]
    $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    if ($actual -ine $expected) {
        throw "SHA-256 mismatch for WinGet asset '$($Asset.name)'."
    }
}

function Assert-MicrosoftSignature {
    param([string]$Path)

    $sig = Get-AuthenticodeSignature -FilePath $Path
    if ($sig.Status -ne 'Valid' -or -not $sig.SignerCertificate -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') {
        throw "Microsoft signature check failed for '$Path' (status: $($sig.Status))."
    }
}

function Ensure-WinGet {
    if (Test-WinGet) {
        $ver = ((& winget --version 2>&1) | Out-String).Trim()
        Write-Aegis ('  WinGet {0} ready.' -f $ver) -Style Success
        & winget source update --accept-source-agreements --disable-interactivity | Out-Null
        return
    }

    Write-Aegis '  WinGet missing or broken; bootstrapping latest stable release...' -Style Warning
    $headers = @{ 'User-Agent' = 'AEGIS-Windows-Gaming-Installer'; 'Accept' = 'application/vnd.github+json' }
    if ($env:GITHUB_TOKEN) { $headers.Authorization = 'Bearer {0}' -f $env:GITHUB_TOKEN }

    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/microsoft/winget-cli/releases/latest' `
        -Headers $headers -UseBasicParsing

    $bundleName = 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle'
    $depsName = 'DesktopAppInstaller_Dependencies.zip'
    $bundleAsset = @($release.assets | Where-Object { $_.name -eq $bundleName }) | Select-Object -First 1
    $depsAsset = @($release.assets | Where-Object { $_.name -eq $depsName }) | Select-Object -First 1
    if (-not $bundleAsset -or -not $depsAsset) {
        throw "WinGet release '$($release.tag_name)' is missing required assets."
    }

    $tempRoot = Join-Path $env:TEMP ('AEGIS-WinGet-' + [guid]::NewGuid().ToString('N'))
    $bundlePath = Join-Path $tempRoot $bundleName
    $depsZip = Join-Path $tempRoot $depsName
    $depsDir = Join-Path $tempRoot 'deps'
    New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

    try {
        Invoke-WebRequest -Uri $bundleAsset.browser_download_url -OutFile $bundlePath -UseBasicParsing -Headers @{ 'User-Agent' = 'AEGIS' }
        Invoke-WebRequest -Uri $depsAsset.browser_download_url -OutFile $depsZip -UseBasicParsing -Headers @{ 'User-Agent' = 'AEGIS' }

        Assert-ReleaseAssetHash -Asset $bundleAsset -Path $bundlePath
        Assert-ReleaseAssetHash -Asset $depsAsset -Path $depsZip
        Expand-Archive -LiteralPath $depsZip -DestinationPath $depsDir -Force

        Assert-MicrosoftSignature -Path $bundlePath
        $archPat = if ((Get-NativeArchitecture) -eq 'ARM64') { 'arm64' } else { 'x64' }
        $deps = @(Get-ChildItem -LiteralPath $depsDir -Recurse -File | Where-Object {
            $_.Extension -eq '.appx' -and ($_.Name -match $archPat -or $_.Name -match 'neutral')
        })
        foreach ($d in $deps) { Assert-MicrosoftSignature -Path $d.FullName }

        $addParams = @{ Path = $bundlePath; ForceApplicationShutdown = $true; ErrorAction = 'Stop' }
        if ($deps.Count -gt 0) { $addParams.DependencyPath = @($deps.FullName) }
        Add-AppxPackage @addParams
        Write-Aegis ('  WinGet {0} installed.' -f $release.tag_name) -Style Success
    }
    finally {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    if (-not (Test-WinGet)) { throw 'WinGet is still unavailable after bootstrap.' }
    & winget source update --accept-source-agreements --disable-interactivity | Out-Null
}

function Add-Result {
    param(
        [object]$Package,
        [ValidateSet('Installed', 'Current', 'Failed', 'Planned')][string]$Status,
        [int]$ExitCode = 0,
        [string]$Detail = ''
    )

    $script:Results.Add([pscustomobject]@{
        Id       = $Package.Id
        Name     = $Package.Name
        Group    = $Package.Group
        Status   = $Status
        ExitCode = $ExitCode
        Detail   = $Detail
    })
}

function Install-WinGetPackage {
    param(
        [object]$Package,
        [switch]$ForceInstall
    )

    try {
        $wgArgs = @(
            'install', '--exact', '--id', $Package.Id,
            '--source', 'winget',
            '--accept-package-agreements',
            '--accept-source-agreements',
            '--disable-interactivity',
            '--silent'
        )
        if ($ForceInstall) { $wgArgs += '--force' }

        # Stable HRESULTs WinGet returns when already installed / no applicable update / pinned.
        $currentCodes = @(-1978335189, -1978335135, -1978334963, -1978334962, -1978335153)
        $output = ''
        $exitCode = 1

        for ($attempt = 1; $attempt -le 3; $attempt++) {
            Write-AegisLog -Message ('winget install {0} (attempt {1}/3)' -f $Package.Id, $attempt)
            $output = & winget @wgArgs 2>&1 | Out-String
            $exitCode = $LASTEXITCODE
            Add-Content -LiteralPath $script:LogPath -Value $output -Encoding UTF8

            if ($currentCodes -contains $exitCode) {
                Add-Result -Package $Package -Status Current -ExitCode $exitCode
                return
            }
            if ($exitCode -eq 0 -or $exitCode -eq 3010) {
                if ($exitCode -eq 3010) { $script:RebootRequired = $true }
                Add-Result -Package $Package -Status Installed -ExitCode $exitCode
                return
            }
            if ($output -match 'reboot|restart') { $script:RebootRequired = $true }
            if ($attempt -lt 3) { Start-Sleep -Seconds (2 * $attempt) }
        }

        $clean = $output -replace ([regex]::Escape([string][char]27) + '\[[0-?]*[ -/]*[@-~]'), ''
        $lastLine = $clean -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1
        $lastLine = if ($null -eq $lastLine) { '' } else { $lastLine.Trim() }
        if ($lastLine.Length -gt 140) { $lastLine = $lastLine.Substring(0, 137) + '...' }

        $hex = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$exitCode), 0)
        $detail = 'WinGet exit 0x{0:X8}' -f $hex
        if ($lastLine) { $detail += ': ' + $lastLine }
        Add-Result -Package $Package -Status Failed -ExitCode $exitCode -Detail $detail
    }
    catch {
        Add-Result -Package $Package -Status Failed -ExitCode 1 -Detail $_.Exception.Message
    }
}

function Install-WindowsFeaturePackage {
    param([object]$Package)

    try {
        if (-not (Test-IsAdministrator)) {
            throw ('{0} requires administrator privileges.' -f $Package.Name)
        }
        $feat = Get-WindowsOptionalFeature -Online -FeatureName $Package.FeatureName
        if ($feat.State -eq 'Enabled') {
            Add-Result -Package $Package -Status Current
            return
        }
        $res = Enable-WindowsOptionalFeature -Online -FeatureName $Package.FeatureName -All -NoRestart -ErrorAction Stop
        if ($res.RestartNeeded) { $script:RebootRequired = $true }
        Add-Result -Package $Package -Status Installed
    }
    catch {
        Add-Result -Package $Package -Status Failed -ExitCode 1 -Detail $_.Exception.Message
    }
}

function Test-IsAdministrator {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator
    )
}

function ConvertTo-Literal {
    param([AllowNull()][object]$Value)
    if ($null -eq $Value) { return '$null' }
    return "'{0}'" -f ("$Value" -replace "'", "''")
}

function Start-AegisElevated {
    param(
        [string[]]$ResolvedGroups,
        [bool]$UseForce
    )

    $engine = (Get-Process -Id $PID).Path
    if ($script:RunningFromFile) {
        $parts = @('&', (ConvertTo-Literal $PSCommandPath), '-Elevated')
    }
    else {
        $parts = @(
            '$s = (Invoke-RestMethod -UseBasicParsing -Uri', (ConvertTo-Literal $script:AegisSourceUrl), ');',
            '& ([scriptblock]::Create($s)) -Elevated'
        )
    }

    $forward = @{} + $script:AegisBoundParameters
    $forward['LogPath'] = $script:LogPath
    if ($ResolvedGroups.Count -gt 0 -and -not $forward.ContainsKey('Only')) {
        $forward['Only'] = $ResolvedGroups
        $forward.Remove('Skip') | Out-Null
    }
    if ($UseForce) { $forward['Force'] = $true }

    foreach ($entry in $forward.GetEnumerator()) {
        if ($entry.Key -eq 'Elevated') { continue }
        if ($entry.Value -is [bool] -or $entry.Value -is [System.Management.Automation.SwitchParameter]) {
            if ([bool]$entry.Value) { $parts += '-{0}' -f $entry.Key }
            continue
        }
        $parts += '-{0}' -f $entry.Key
        $val = if ($entry.Value -is [array]) { ($entry.Value | ForEach-Object { "$_" }) -join ',' } else { $entry.Value }
        $parts += ConvertTo-Literal $val
    }

    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(($parts -join ' ')))
    Write-Aegis '  Requesting administrator privileges (continuing in elevated window)...' -Style Warning

    try {
        $proc = Start-Process -FilePath $engine -Verb RunAs -Wait -PassThru `
            -ArgumentList @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded)
    }
    catch {
        $code = if ($_.Exception.PSObject.Properties['NativeErrorCode']) { $_.Exception.NativeErrorCode } else { 0 }
        if ($code -eq 1223 -or $_.Exception.Message -match 'cancel') {
            Write-Aegis '  UAC prompt cancelled. Nothing was changed.' -Style Warning
            return 0
        }
        throw
    }

    if ($proc.ExitCode -eq -1073741510) {
        Write-Aegis '  Elevated window was closed early. Run AEGIS again to finish.' -Style Warning
        return 2
    }
    if (Test-Path -LiteralPath $script:LogPath) {
        Write-Aegis ('  LOG  {0}' -f $script:LogPath) -Style Muted
    }
    return $proc.ExitCode
}

function Format-Duration {
    param([TimeSpan]$Duration)
    if ($Duration.TotalMinutes -ge 1) {
        return '{0}m {1:D2}s' -f [int][Math]::Floor($Duration.TotalMinutes), $Duration.Seconds
    }
    return '{0}s' -f [int][Math]::Ceiling($Duration.TotalSeconds)
}

function Set-WindowTitle {
    param([string]$Text)
    if ([Console]::IsOutputRedirected) { return }
    try { $Host.UI.RawUI.WindowTitle = $Text } catch { }
}

function Show-Plan {
    param([object[]]$Packages)

    Write-Aegis ('  PLAN  {0} items' -f $Packages.Count) -Style Accent
    foreach ($g in @($Packages | Select-Object -ExpandProperty Group -Unique)) {
        $members = @($Packages | Where-Object { $_.Group -eq $g })
        foreach ($m in $members) {
            Write-AegisLog -Message ('PLAN  {0}  [{1}]' -f $m.Name, $m.Id)
        }
        Write-Aegis ('    {0,-10} {1,2} items' -f $g, $members.Count) -Style Muted -SkipLog
    }
    Write-Host ''
}

function Invoke-Deployment {
    param([object[]]$Packages)

    $live = -not [Console]::IsOutputRedirected
    $total = $Packages.Count
    $digits = ([string]$total).Length
    $currentGroup = ''
    $index = 0

    foreach ($pkg in $Packages) {
        $index++
        if ($pkg.Group -ne $currentGroup) {
            $currentGroup = $pkg.Group
            Write-Host ''
            Write-Aegis ('  {0}' -f $currentGroup.ToUpperInvariant()) -Style Purple
        }

        $counter = '{0}/{1}' -f ([string]$index).PadLeft($digits, '0'), $total
        Set-WindowTitle ('AEGIS  {0}  {1}' -f $counter, $pkg.Name)

        $pending = '  {0}  [{1}]  {2,-36} WORKING' -f (Get-Glyph Pending), $counter, $pkg.Name
        if ($live) { Write-Aegis $pending -Style Muted -NoNewline -SkipLog }

        $sw = [Diagnostics.Stopwatch]::StartNew()
        if ($pkg.Kind -eq 'WindowsFeature') {
            Install-WindowsFeaturePackage -Package $pkg
        }
        else {
            Install-WinGetPackage -Package $pkg -ForceInstall:$script:AegisForce
        }
        $sw.Stop()

        $res = $script:Results[$script:Results.Count - 1]
        $glyph = if ($res.Status -eq 'Failed') { Get-Glyph Fail } else { Get-Glyph Ok }
        $style = switch ($res.Status) {
            'Installed' { 'Success' }
            'Failed'    { 'Failure' }
            default     { 'Muted' }
        }
        $line = '  {0}  [{1}]  {2,-36} {3,-9} {4}' -f `
            $glyph, $counter, $pkg.Name, $res.Status.ToUpperInvariant(), (Format-Duration $sw.Elapsed)
        if ($live) {
            Write-Host "`r" -NoNewline
            $line = $line.PadRight($pending.Length)
        }
        Write-Aegis $line -Style $style
        if ($res.Status -eq 'Failed' -and $res.Detail) {
            Write-Aegis ('           {0}' -f $res.Detail) -Style Failure
        }
    }
}

function Show-Summary {
    param([TimeSpan]$Elapsed)

    $installed = @($script:Results | Where-Object { $_.Status -eq 'Installed' }).Count
    $current   = @($script:Results | Where-Object { $_.Status -eq 'Current' }).Count
    $failed    = @($script:Results | Where-Object { $_.Status -eq 'Failed' })
    $planned   = @($script:Results | Where-Object { $_.Status -eq 'Planned' }).Count

    Write-Host ''
    if ($planned -gt 0) {
        Write-Aegis ('  PREVIEW COMPLETE  |  {0} items planned  |  nothing changed' -f $planned) -Style Success
    }
    else {
        $sumStyle = if ($failed.Count -gt 0) { 'Warning' } else { 'Success' }
        Write-Aegis ('  DONE  |  {0} installed  |  {1} current  |  {2} failed  |  {3}' -f `
            $installed, $current, $failed.Count, (Format-Duration $Elapsed)) -Style $sumStyle
    }

    if ($failed.Count -gt 0) {
        Write-Host ''
        Write-Aegis '  FAILED ITEMS' -Style Failure
        foreach ($f in $failed) {
            Write-Aegis ('    {0} {1}' -f (Get-Glyph Fail), $f.Name) -Style Failure
            if ($f.Detail) { Write-Aegis ('      {0}' -f $f.Detail) -Style Muted }
        }
    }

    if ($script:RebootRequired) {
        Write-Host ''
        Write-Aegis '  RESTART RECOMMENDED: Reboot Windows to finish runtime setup.' -Style Warning
    }
    Write-Host ''
    Write-Aegis ('  LOG  {0}' -f $script:LogPath) -Style Muted
}

function Invoke-Aegis {
    try {
        if ($Help) {
            Show-AegisHelp
            return 0
        }

        $manifest = @(Get-AegisManifest)

        if ($List) {
            $manifest | Select-Object Group, Name, Id, Kind, Arch | Format-Table -AutoSize | Out-String -Width 240 | Write-Host
            return 0
        }

        if (-not $script:AegisIsWindows) {
            throw 'AEGIS requires Windows 10 or Windows 11.'
        }

        $hasFilter = (@($Only).Count -gt 0) -or (@($Skip).Count -gt 0)
        $groups = @(Resolve-SelectedGroups -OnlyGroups $Only -SkipGroups $Skip)

        if (-not $Unattended -and -not $hasFilter -and -not $Elevated) {
            $groups = Show-ToggleMenu -Manifest $manifest -InitialGroups $groups
            if ($null -eq $groups) {
                Write-Aegis '  Cancelled. Nothing was changed.' -Style Warning
                return 0
            }
        }

        $selected = @(Get-SelectedPackages -Manifest $manifest -Groups $groups)
        if ($selected.Count -eq 0) {
            throw 'No packages matched your selection.'
        }

        if (-not $DryRun -and -not (Test-IsAdministrator)) {
            if ($Elevated) { throw 'Administrator access was not granted.' }
            return (Start-AegisElevated -ResolvedGroups $groups -UseForce $script:AegisForce)
        }

        if ($Elevated -and -not [Console]::IsOutputRedirected) {
            try { [Console]::Clear() } catch { }
        }
        if (-not $Unattended -or $DryRun -or $Elevated) {
            Show-Banner
        }

        Write-AegisLog -Message ('AEGIS {0} started. Groups: {1}' -f $script:AegisVersion, ($groups -join ','))
        Show-Plan -Packages $selected

        if ($hasFilter -and -not $Unattended -and -not $DryRun -and -not $Elevated) {
            $reply = Read-Host ('Install {0} items? [Y/n]' -f $selected.Count)
            if ($reply -match '^[Nn]') {
                Write-Aegis '  Cancelled. Nothing was changed.' -Style Warning
                return 0
            }
        }

        $sw = [Diagnostics.Stopwatch]::StartNew()
        if ($DryRun) {
            Write-Aegis '  Dry run: no changes will be made.' -Style Warning
            foreach ($pkg in $selected) { Add-Result -Package $pkg -Status Planned }
        }
        else {
            Disable-QuickEdit
            Ensure-WinGet
            Invoke-Deployment -Packages $selected
        }
        $sw.Stop()
        Set-WindowTitle 'AEGIS'

        Show-Summary -Elapsed $sw.Elapsed
        $failCount = @($script:Results | Where-Object { $_.Status -eq 'Failed' }).Count

        if (-not $Unattended -and (Test-InteractiveConsole)) {
            Write-Host ''
            Write-Aegis '  Press L to open log, or any other key to exit.' -Style Muted -SkipLog
            $k = [Console]::ReadKey($true)
            if ($k.Key -eq 'L') {
                try { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $script:LogPath) } catch { }
            }
        }

        return $(if ($failCount -gt 0) { 2 } else { 0 })
    }
    catch {
        try {
            Write-Aegis ('  FATAL  {0}' -f $_.Exception.Message) -Style Failure
            Write-AegisLog -Message $_.ScriptStackTrace -Level ERROR
            Write-Aegis ('  LOG  {0}' -f $script:LogPath) -Style Muted
        }
        catch { Write-Error $_ }
        return 1
    }
}

$aegisExitCode = Invoke-Aegis
$global:LASTEXITCODE = $aegisExitCode
if ($script:RunningFromFile) {
    exit $aegisExitCode
}
