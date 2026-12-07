<#
.SYNOPSIS
  Builds the release of the Russian PoB PoE2: a portable zip and (when Inno Setup is
  installed) a setup .exe.

.DESCRIPTION
  1. Collects the tracked files of src/ (without Export/) and runtime/ into one flat folder,
     the same layout as the official portable release.
  2. Writes manifest.xml with branch/platform set (release mode, not devMode) and update
     sources pointing at OUR repository, so the auto-updater never pulls the English upstream.
  3. Zips the folder and, if ISCC.exe is found, builds the installer from installer.iss.

  Works in Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools/release/build-release.ps1 -Version 0.1.0
#>
param(
	[Parameter(Mandatory = $true)][string]$Version,
	[string]$OutDir = "dist",
	[string]$Repo = "legendaryguides/ru-pob",
	# Branch the updater reads manifest.xml and files from. The "beta" checkbox in Options
	# switches it to "beta", unchecking it back to "master", so the release workflow keeps both.
	[string]$Branch = "master",
	[string]$Iscc = ""
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
Set-Location $root

$appName = "PathOfBuilding-PoE2-RU"
$outDirFull = Join-Path $root $OutDir
$stage = Join-Path $outDirFull "$appName-$Version"
$manifestOut = Join-Path $outDirFull "manifest.xml"

if (git status --porcelain -- src runtime) {
	Write-Warning "src/ or runtime/ has uncommitted changes; they go into the build as they are."
}

# --- File list --------------------------------------------------------------------------
# Only tracked files: no Builds/, reports, imgui.ini, GGPK cache and other local leftovers.
$defaultFiles = @("changelog.txt", "help.txt", "LICENSE.md")
$entries = New-Object System.Collections.Generic.List[object]
foreach ($f in $defaultFiles) {
	$entries.Add([pscustomobject]@{ Part = "default"; Name = $f; Src = $f })
}
foreach ($line in (git -c core.quotepath=off ls-files -- src runtime)) {
	if ($line -like "src/Export/*") { continue }
	if ($line -like "src/*") {
		$entries.Add([pscustomobject]@{ Part = "program"; Name = $line.Substring(4); Src = $line })
	} else {
		$entries.Add([pscustomobject]@{ Part = "runtime"; Name = $line.Substring(8); Src = $line })
	}
}

# --- Hashing like update_manifest.py / UpdateCheck.lua ----------------------------------
# Text files (no NUL byte) are hashed with CRLF line endings, so the hash doesn't depend on
# how git checked them out; UpdateCheck.lua accepts both LF and CRLF content for the hash.
Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Security.Cryptography;
public static class PobReleaseHash {
	public static string Sha1(string path) {
		byte[] data = File.ReadAllBytes(path);
		if (Array.IndexOf(data, (byte)0) < 0) {
			var ms = new MemoryStream(data.Length + data.Length / 16);
			for (int i = 0; i < data.Length; i++) {
				byte b = data[i];
				if (b == 13) {
					if (i + 1 < data.Length && data[i + 1] == 10) i++;
					ms.WriteByte(13); ms.WriteByte(10);
				} else if (b == 10) {
					ms.WriteByte(13); ms.WriteByte(10);
				} else {
					ms.WriteByte(b);
				}
			}
			data = ms.ToArray();
		}
		using (var sha = SHA1.Create()) {
			return BitConverter.ToString(sha.ComputeHash(data)).Replace("-", "").ToLowerInvariant();
		}
	}
}
"@

# --- Stage folder -----------------------------------------------------------------------
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force $stage | Out-Null

$seen = @{}
foreach ($e in $entries) {
	# On disk the exe has real spaces; in the manifest the name keeps {space} (UpdateCheck
	# maps it back to a space locally and downloads the file by the {space} name from git).
	$diskName = $e.Name.Replace("{space}", " ")
	$key = $diskName.ToLowerInvariant()
	if ($seen.ContainsKey($key)) { throw "Two files map to '$diskName' in the release folder" }
	$seen[$key] = $true
	$dest = Join-Path $stage $diskName
	$destDir = Split-Path $dest -Parent
	if (-not (Test-Path $destDir)) { New-Item -ItemType Directory -Force $destDir | Out-Null }
	Copy-Item -LiteralPath (Join-Path $root $e.Src) -Destination $dest
	$e | Add-Member -NotePropertyName Sha1 -NotePropertyValue ([PobReleaseHash]::Sha1($dest))
}

# --- manifest.xml -----------------------------------------------------------------------
$base = "https://raw.githubusercontent.com/$Repo/{branch}/"
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("<?xml version='1.0' encoding='UTF-8'?>")
[void]$sb.AppendLine("<PoBVersion>")
[void]$sb.AppendLine("`t<Version number=`"$Version`" branch=`"$Branch`" platform=`"win32`" />")
[void]$sb.AppendLine("`t<Source part=`"default`" url=`"$base`" />")
[void]$sb.AppendLine("`t<Source part=`"runtime`" platform=`"win32`" url=`"${base}runtime/`" />")
[void]$sb.AppendLine("`t<Source part=`"program`" url=`"${base}src/`" />")
$sorted = $entries | Sort-Object @{ Expression = { $_.Part } }, @{ Expression = { $_.Name.ToLowerInvariant() } }
foreach ($e in $sorted) {
	$name = [System.Security.SecurityElement]::Escape($e.Name)
	$rt = ""
	if ($e.Name -match "\.(dll|exe)$") { $rt = " runtime=`"win32`"" }
	[void]$sb.AppendLine("`t<File name=`"$name`" part=`"$($e.Part)`"$rt sha1=`"$($e.Sha1)`" />")
}
[void]$sb.AppendLine("</PoBVersion>")
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $stage "manifest.xml"), $sb.ToString(), $utf8)
[System.IO.File]::WriteAllText($manifestOut, $sb.ToString(), $utf8)
Write-Host "Staged $($entries.Count) files in $stage"

# --- Zip ----------------------------------------------------------------------------------
$zip = Join-Path $outDirFull "$appName-$Version.zip"
if (Test-Path $zip) { Remove-Item -Force $zip }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $true)
Write-Host "Portable: $zip"

# --- Installer ----------------------------------------------------------------------------
if (-not $Iscc) {
	$cmd = Get-Command ISCC.exe -ErrorAction SilentlyContinue
	if ($cmd) { $Iscc = $cmd.Source }
}
if (-not $Iscc) {
	foreach ($p in @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe")) {
		if ($p -and (Test-Path $p)) { $Iscc = $p; break }
	}
}
if (-not $Iscc) {
	Write-Warning "Inno Setup (ISCC.exe) not found, the installer is skipped. Install: winget install JRSoftware.InnoSetup"
	exit 0
}
& $Iscc "/DAppVersion=$Version" "/DSourceDir=$stage" "/DOutputDir=$outDirFull" "/DOutputName=$appName-Setup-$Version" (Join-Path $PSScriptRoot "installer.iss")
if ($LASTEXITCODE -ne 0) { throw "ISCC failed with exit code $LASTEXITCODE" }
Write-Host "Installer: $(Join-Path $outDirFull "$appName-Setup-$Version.exe")"
