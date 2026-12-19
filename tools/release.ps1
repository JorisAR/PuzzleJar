<#
.SYNOPSIS
  Builds PuzzleJar for web + Android, and (with -Publish) ships it.

.DESCRIPTION
  Default (no switches):
    1. Bumps the Android version code in export_presets.cfg (+1).
    2. Exports the Web preset to build/web (served by GitHub Pages).
    3. Exports a release-signed APK to build/android/PuzzleJar.apk.
  Then commit build/web + export_presets.cfg with your other changes.

  -Publish (only when the owner has said to push):
    1. Requires branch main and a clean working tree.
    2. Pushes main to origin (the Pages workflow redeploys build/web).
    3. Uploads the APK to the rolling GitHub release tagged "android",
       replacing the previous APK, and updates its notes.

  Direct APK link: https://github.com/JorisAR/PuzzleJar/releases/download/android/PuzzleJar.apk

.PARAMETER Publish
  Push and upload instead of building.

.PARAMETER VersionName
  Optional new human-readable version (e.g. 0.2.0) written to the Android preset.
#>
param(
	[switch]$Publish,
	[string]$VersionName
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Godot = "D:\GodotGames\_godot_source\native\Godot_v4.7.2-stable_win64_console.exe"
$Presets = Join-Path $Root "export_presets.cfg"
$Apk = Join-Path $Root "build\android\PuzzleJar.apk"
$Secrets = Join-Path $Root "keys\release.json"
$Tag = "android"

function Get-PresetValue([string]$key) {
	$m = Select-String -Path $Presets -Pattern "^$([regex]::Escape($key))=(.*)$" | Select-Object -First 1
	if (-not $m) { throw "$key not found in export_presets.cfg" }
	return $m.Matches[0].Groups[1].Value.Trim('"')
}

function Set-PresetValue([string]$key, [string]$value) {
	$text = [IO.File]::ReadAllText($Presets)
	$text = [regex]::Replace($text, "(?m)^$([regex]::Escape($key))=.*$", "$key=$value")
	[IO.File]::WriteAllText($Presets, $text)
}

function Get-Gh {
	$cmd = Get-Command gh -ErrorAction SilentlyContinue
	if ($cmd) { return $cmd.Source }
	$fallback = "C:\Program Files\GitHub CLI\gh.exe"
	if (Test-Path $fallback) { return $fallback }
	throw "GitHub CLI not found. Install it with: winget install GitHub.cli"
}

function Invoke-Export([string]$preset, [string]$out) {
	Write-Host "Exporting $preset -> $out"
	New-Item -ItemType Directory -Force (Split-Path -Parent $out) | Out-Null
	# Windows PowerShell turns native stderr into errors; judge by exit code instead.
	$ErrorActionPreference = "Continue"
	$log = & $Godot --headless --path $Root --export-release $preset $out 2>&1
	$code = $LASTEXITCODE
	$log | Where-Object { "$_" -match "ERROR|WARNING|error:" } | ForEach-Object { Write-Host "  $_" }
	if ($code -ne 0 -or -not (Test-Path $out)) { throw "Export of $preset failed (exit $code)" }
}

# Stamps the page and version.txt with the build number and adds the script that compares them.
function Add-WebUpdate([string]$dir, [string]$build) {
	$page = Join-Path $dir "index.html"
	$text = [IO.File]::ReadAllText($page)
	if (-not $text.Contains("</head>")) { throw "No </head> in $page" }
	$js = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "web_update.js")).Replace("__BUILD__", $build)
	[IO.File]::WriteAllText($page, $text.Replace("</head>", "<script>`n$js</script>`n</head>"))
	[IO.File]::WriteAllText((Join-Path $dir "version.txt"), $build)
}

# Godot's service worker fills its cache through the browser's own one, so right after a deploy it can
# save old files under the new version. Make it ask the server.
function Repair-ServiceWorker([string]$file) {
	$text = [IO.File]::ReadAllText($file)
	$edits = @(
		@('cache.addAll(CACHED_FILES)', "cache.addAll(CACHED_FILES.map((f) => new Request(f, { cache: 'reload' })))"),
		@('response = await self.fetch(event.request);', "response = await (event.request.mode === 'navigate' ? self.fetch(event.request) : self.fetch(event.request, { cache: 'no-cache' }));")
	)
	foreach ($e in $edits) {
		if (-not $text.Contains($e[0])) { throw "Service worker template changed: '$($e[0])' not found" }
		$text = $text.Replace($e[0], $e[1])
	}
	[IO.File]::WriteAllText($file, $text)
}

Push-Location $Root
try {
	if (-not $Publish) {
		# ---------- build ----------
		if (-not (Test-Path $Secrets)) { throw "Missing $Secrets (release keystore settings)." }
		$s = Get-Content $Secrets -Raw | ConvertFrom-Json

		$code = [int](Get-PresetValue "version/code") + 1
		Set-PresetValue "version/code" "$code"
		if ($VersionName) { Set-PresetValue "version/name" "`"$VersionName`"" }
		$name = Get-PresetValue "version/name"
		Write-Host "Version $name (code $code)"

		Invoke-Export "Web" (Join-Path $Root "build\web\index.html")
		Repair-ServiceWorker (Join-Path $Root "build\web\index.service.worker.js")
		Add-WebUpdate (Join-Path $Root "build\web") "$code"

		$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $s.keystore
		$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $s.user
		$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $s.password
		try {
			if (Test-Path $Apk) { Remove-Item $Apk }
			Invoke-Export "Android" $Apk
		} finally {
			Remove-Item Env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH, Env:GODOT_ANDROID_KEYSTORE_RELEASE_USER, Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
		}

		Write-Host ""
		Write-Host "Built $name (code $code). Next: commit build/web and export_presets.cfg with your changes."
		Write-Host "Publish (push + APK upload) with: tools\release.ps1 -Publish"
		return
	}

	# ---------- publish ----------
	# git/gh write progress to stderr; judge by exit codes instead.
	$ErrorActionPreference = "Continue"
	$gh = Get-Gh
	& $gh auth status *> $null
	if ($LASTEXITCODE -ne 0) { throw "GitHub CLI is not signed in. Run: gh auth login" }

	$branch = (git rev-parse --abbrev-ref HEAD).Trim()
	if ($branch -ne "main") { throw "On branch '$branch'; publish from main." }
	if (git status --porcelain) { throw "Working tree is not clean; commit first." }
	if (-not (Test-Path $Apk)) { throw "No APK at $Apk; run tools\release.ps1 first." }

	$sha = (git rev-parse --short HEAD).Trim()
	$name = Get-PresetValue "version/name"
	$code = Get-PresetValue "version/code"

	Write-Host "Pushing main ($sha)"
	git push origin main 2>&1 | ForEach-Object { "$_" }
	if ($LASTEXITCODE -ne 0) { throw "git push failed" }

	$notes = "PuzzleJar $name (version code $code), built from $sha.`n`n" +
		"Download **PuzzleJar.apk** below and open it on your Android phone. " +
		"Android will ask you to allow installs from your browser, and Play Protect may warn about an unknown developer: tap Install anyway.`n`n" +
		"Prefer the browser? Play at https://jorisar.github.io/PuzzleJar/"

	& $gh release view $Tag *> $null
	if ($LASTEXITCODE -ne 0) {
		Write-Host "Creating release '$Tag'"
		& $gh release create $Tag $Apk --target main --title "PuzzleJar for Android" --notes $notes --latest
	} else {
		Write-Host "Updating release '$Tag'"
		& $gh release upload $Tag $Apk --clobber
		if ($LASTEXITCODE -eq 0) { & $gh release edit $Tag --notes $notes }
	}
	if ($LASTEXITCODE -ne 0) { throw "Release upload failed" }
	Write-Host "Done: https://github.com/JorisAR/PuzzleJar/releases/tag/$Tag"
} finally {
	Pop-Location
}
