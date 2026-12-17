<div align="center">

# AEGIS

**One command. Ready for any PC game.**

![README visits](https://count.getloli.com/@marek-codex.aegis?theme=booru-lewd)

[![Validation](https://img.shields.io/github/actions/workflow/status/Marek-Codex/AEGIS/validate.yml?branch=main&style=flat-square&label=Validation&logo=githubactions&logoColor=white)](https://github.com/Marek-Codex/AEGIS/actions/workflows/validate.yml)
[![Latest Release](https://img.shields.io/github/v/release/Marek-Codex/AEGIS?style=flat-square&color=3CA0FF&label=Release)](https://github.com/Marek-Codex/AEGIS/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Marek-Codex/AEGIS/total?style=flat-square&color=A03CFF&label=Downloads)](https://github.com/Marek-Codex/AEGIS/releases)
[![Stars](https://img.shields.io/github/stars/Marek-Codex/AEGIS?style=flat-square&color=F0B35A&label=Stars)](https://github.com/Marek-Codex/AEGIS/stargazers)

![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011-3CA0FF?style=flat-square&logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-07111C?style=flat-square&logo=powershell&logoColor=white)
![Zero Binaries](https://img.shields.io/badge/Pure%20PS1-Zero%20Binaries-4ED6A7?style=flat-square)
[![License](https://img.shields.io/badge/license-MIT-A03CFF?style=flat-square)](LICENSE)

</div>

**Automated Essentials for Gaming Installation System** — a clean-room, single-script spiritual successor to `PC-Gaming-Redists`. One command sets up a fresh Windows machine with the shared runtimes PC games expect via WinGet and Windows optional features.

No bundled binaries in git, no registry folklore, no debloat presets, no browsers or launchers.

## Quick start

Open **PowerShell** (you don't need to open it as admin; AEGIS elevates once when it's ready to install) and run:

```powershell
irm https://raw.githubusercontent.com/Marek-Codex/AEGIS/main/Install.ps1 | iex
```

Or download [`Install.bat`](Install.bat) and double-click it. If `Install.ps1` is beside it, the batch file uses that copy; otherwise it pulls the current script into `%TEMP%` and cleans up after itself.

> Want a pinned release instead of `main`? Grab `AEGIS-<version>.bat` or `Install.ps1` from [Releases](https://github.com/Marek-Codex/AEGIS/releases/latest).

## What it installs

Running AEGIS without flags opens a single-screen toggle menu. Everything below is **on by default** except `Legacy`, which you can flip on if an older game needs it:

| Group | Default | What's in it |
| --- | --- | --- |
| `VC++` | On | Visual C++ Redistributables 2005 through v14 (x86 + native 64-bit) |
| `DotNet` | On | .NET Desktop Runtimes 3.1 through 10 |
| `AspNet` | On | ASP.NET Core Runtimes 2.1 through 10 |
| `Gaming` | On | DirectX, XNA Framework, OpenAL, Edge WebView2, PhysX, PhysX Legacy, DirectPlay |
| `Extras` | On | NanaZip and PowerShell 7 |
| `Java` | On | Amazon Corretto 25 JDK (modern Minecraft / Java apps) |
| `Legacy` | Off | `.NET Framework 3.5` Windows feature (includes 2.0 and 3.0) |

- **x86 + x64:** 64-bit Windows still gets x86 VC++ and .NET runtimes because older 32-bit games and launchers need them. Arm64 gets native packages where available.
- **WinGet bootstrap:** If `winget` is missing or broken on a fresh install, AEGIS grabs the latest stable `winget-cli` release from GitHub, verifies its SHA-256 hash and Microsoft Authenticode signature, and installs it.
- **Logs:** Every run writes a full log under `%TEMP%\AEGIS-<COMPUTERNAME>-<TIMESTAMP>-<PID>.log`. Press `L` at the end of an interactive run to open it.

## CLI & unattended

```powershell
# Unattended install of the default stack (-Unattend works too)
.\Install.ps1 -Unattended

# Dry run without changing anything
.\Install.ps1 -DryRun -Unattended

# Install only specific groups
.\Install.ps1 -Only VC++,DotNet,Gaming -Unattended

# Install defaults, skipping ASP.NET and Java
.\Install.ps1 -Skip AspNet,Java -Unattended

# Reinstall packages that are already present
.\Install.ps1 -Force -Unattended

# List every package ID in the manifest
.\Install.ps1 -List
```

Exit codes: `0` = success (or UAC cancelled), `1` = fatal error, `2` = one or more items failed or the elevated window was closed early.

<details>
<summary><code>autounattend.xml</code> (<code>FirstLogonCommands</code>) example for fresh Windows installs</summary>

Run under `FirstLogonCommands` once a real user session exists so WinGet works:

```xml
<SynchronousCommand wcm:action="add">
  <Order>1</Order>
  <RequiresUserInput>false</RequiresUserInput>
  <CommandLine>powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "&amp; ([scriptblock]::Create((irm https://raw.githubusercontent.com/Marek-Codex/AEGIS/main/Install.ps1))) -Unattended"</CommandLine>
  <Description>AEGIS Gaming Runtimes</Description>
</SynchronousCommand>
```

</details>

## Stats & Star History

<div align="center">

<a href="https://star-history.com/#Marek-Codex/AEGIS&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=Marek-Codex/AEGIS&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=Marek-Codex/AEGIS&type=Date" />
    <img alt="AEGIS Star History Chart" src="https://api.star-history.com/svg?repos=Marek-Codex/AEGIS&type=Date" width="600" />
  </picture>
</a>

![Last Commit](https://img.shields.io/github/last-commit/Marek-Codex/AEGIS?style=flat-square&color=3CA0FF&label=Last%20Commit)
![Repo Size](https://img.shields.io/github/repo-size/Marek-Codex/AEGIS?style=flat-square&color=A03CFF&label=Repo%20Size)
![Commit Activity](https://img.shields.io/github/commit-activity/m/Marek-Codex/AEGIS?style=flat-square&color=4ED6A7&label=Commits%2Fmo)

</div>

## Credit

Inspired by [PC-Gaming-Redists](https://github.com/harryeffinpotter/PC-Gaming-Redists) by [`@harryeffinpotter`](https://github.com/harryeffinpotter). AEGIS is an independent clean-room PowerShell implementation under the [MIT License](LICENSE).
