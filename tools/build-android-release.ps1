# Builds the signed Android App Bundle (.aab) to upload to Google Play.
#
#   powershell -File tools\build-android-release.ps1
#
# Signs with the upload key kept OUTSIDE the project (never commit it):
#   D:\Godot\Magic War\signing-keys\magicwar-upload.keystore
# The password is read from the README next to the key, or asked for if you
# removed it from there. Override the locations with the environment variables
# MAGICWAR_KEYSTORE / GODOT (path to Godot.exe) if they move.
#
# Versions: the version players see ("1.0.0") is the project's
# application/config/version (Project Settings > Application > Config >
# Version); raise it for each release. The version code Play needs (a number
# that must grow with every upload) is set automatically from the date and
# hour (yyMMddHH, e.g. 26120114), so two uploads only clash within one hour.

$ErrorActionPreference = "Stop"
$project = Split-Path $PSScriptRoot -Parent
$godot = if ($env:GODOT) { $env:GODOT } else { "D:\Godot\Godot.exe" }
$keystore = if ($env:MAGICWAR_KEYSTORE) { $env:MAGICWAR_KEYSTORE } else { "D:\Godot\Magic War\signing-keys\magicwar-upload.keystore" }
$tools = "D:\Godot\android-tools"
$out = Join-Path $project "build\android\MagicWar.aab"

if (-not (Test-Path $keystore)) { throw "Upload keystore not found: $keystore" }

# Godot keeps the Java / Android SDK paths in its editor settings, and an open
# Godot window can save old values over them. Put them back if needed.
$settings = Join-Path $env:APPDATA "Godot\editor_settings-4.7.tres"
if (Test-Path $settings) {
	$text = [IO.File]::ReadAllText($settings)
	$fixed = $text -replace 'export/android/java_sdk_path = ".*"', "export/android/java_sdk_path = `"$($tools -replace '\\','/')/jdk17`"" `
		-replace 'export/android/android_sdk_path = ".*"', "export/android/android_sdk_path = `"$($tools -replace '\\','/')/sdk`""
	if ($fixed -ne $text) {
		[IO.File]::WriteAllText($settings, $fixed, (New-Object Text.UTF8Encoding $false))
		Write-Host "== Fixed the Java / Android SDK paths in Godot's editor settings"
	}
}

$readme = Join-Path (Split-Path $keystore) "README - upload key.txt"
$password = $null
if (Test-Path $readme) {
	$line = Select-String -Path $readme -Pattern "^Password:\s+(\S+)" | Select-Object -First 1
	if ($line) { $password = $line.Matches[0].Groups[1].Value }
}
if (-not $password) {
	$secure = Read-Host "Upload key password" -AsSecureString
	$password = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}

# Godot reads the release signing settings from these (so they never sit in
# export_presets.cfg).
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $keystore
$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = "upload"
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $password
$env:JAVA_HOME = "$tools\jdk17"
$env:ANDROID_HOME = "$tools\sdk"

New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
if (Test-Path $out) { Remove-Item $out }

# Stamp this build's version code into the Play Store preset (put back after).
$presets = Join-Path $project "export_presets.cfg"
$original = [IO.File]::ReadAllText($presets)
$versionCode = [int](Get-Date -Format "yyMMddHH")
$start = $original.IndexOf('name="Android Play Store"')
if ($start -lt 0) { throw "No 'Android Play Store' preset in export_presets.cfg" }
$codeAt = $original.IndexOf("version/code=", $start)
$codeEnd = $original.IndexOf("`n", $codeAt)
$stamped = $original.Substring(0, $codeAt) + "version/code=$versionCode" + $original.Substring($codeEnd)
[IO.File]::WriteAllText($presets, $stamped, (New-Object Text.UTF8Encoding $false))

Write-Host "== Building signed Play Store bundle (version code $versionCode)..."
try {
	$ErrorActionPreference = "Continue"
	& $godot --headless --path $project --export-release "Android Play Store" $out 2>&1 |
		Where-Object { $_ -notmatch "\[\s*\d+% \]" } | Out-Null
} finally {
	$ErrorActionPreference = "Stop"
	[IO.File]::WriteAllText($presets, $original, (New-Object Text.UTF8Encoding $false))
	Remove-Item Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
}

if (-not (Test-Path $out)) { throw "Build failed: no bundle at $out" }

Write-Host "== Checking the signature..."
$check = & "$tools\jdk17\bin\jarsigner.exe" -verify $out 2>&1 | Out-String
if ($check -notmatch "jar verified") { throw "Signature check failed:`n$check" }
$size = [math]::Round((Get-Item $out).Length / 1MB, 1)
Write-Host ""
$appVersion = (Select-String -Path (Join-Path $project "project.godot") -Pattern '^config/version="([^"]*)"').Matches[0].Groups[1].Value
Write-Host "Signed bundle ready ($size MB): $out"
Write-Host "Version $appVersion (code $versionCode)"
Write-Host "Upload it in Play Console > Test and release > Internal testing."
