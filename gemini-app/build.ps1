$ErrorActionPreference = "Stop"

# Repo layout: <repo>/gemini-app/build.ps1, tools are expected next to the repo
# (override with STATION_TOOLS). Build tools: JDK 17 + Android SDK (platform 28,
# build-tools 34.0.0), see tools/README.md.
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$tools = if ($env:STATION_TOOLS) { $env:STATION_TOOLS } else { Join-Path (Split-Path -Parent $root) "tools" }
$jdk = Join-Path $tools "jdk"
$sdk = Join-Path $tools "sdk"
$bt = Join-Path $sdk "build-tools\34.0.0"
$platform = Join-Path $sdk "platforms\android-28\android.jar"

$javac = Join-Path $jdk "bin\javac.exe"
$keytool = Join-Path $jdk "bin\keytool.exe"
$aapt2 = Join-Path $bt "aapt2.exe"
$d8 = Join-Path $bt "d8.bat"
$zipalign = Join-Path $bt "zipalign.exe"
$apksigner = Join-Path $bt "apksigner.bat"

foreach ($p in @($javac, $keytool, $aapt2, $d8, $zipalign, $apksigner, $platform)) {
    if (-not (Test-Path $p)) { throw "Missing build tool: $p" }
}

$env:JAVA_HOME = $jdk
$env:Path = (Join-Path $jdk "bin") + ";" + $env:Path

$build = Join-Path $root "build"
$classes = Join-Path $build "classes"
$dex = Join-Path $build "dex"
$resOut = Join-Path $build "res"

if (Test-Path $build) { Remove-Item $build -Recurse -Force }
New-Item -ItemType Directory -Force $classes | Out-Null
New-Item -ItemType Directory -Force $dex | Out-Null
New-Item -ItemType Directory -Force $resOut | Out-Null

$unsigned = Join-Path $build "app-unsigned.apk"
$aligned = Join-Path $build "app-aligned.apk"
$apk = Join-Path $root "gemini.apk"
$ks = Join-Path $root "gemini.keystore"
$ksPass = if ($env:GEMINI_KS_PASS) { $env:GEMINI_KS_PASS } else { "gemini123" }

Write-Host "[1/7] aapt2 compile"
& $aapt2 compile --dir (Join-Path $root "res") -o (Join-Path $resOut "compiled.zip")
if ($LASTEXITCODE -ne 0) { throw "aapt2 compile failed" }

Write-Host "[2/7] aapt2 link"
& $aapt2 link -o $unsigned -I $platform --manifest (Join-Path $root "AndroidManifest.xml") -R (Join-Path $resOut "compiled.zip") --auto-add-overlay
if ($LASTEXITCODE -ne 0) { throw "aapt2 link failed" }

Write-Host "[3/7] javac"
$srcFiles = Get-ChildItem (Join-Path $root "java") -Recurse -Filter *.java | ForEach-Object { $_.FullName }
& $javac -encoding UTF-8 -source 8 -target 8 -bootclasspath $platform -d $classes $srcFiles
if ($LASTEXITCODE -ne 0) { throw "javac failed" }

Write-Host "[4/7] d8"
$classFiles = Get-ChildItem $classes -Recurse -Filter *.class | ForEach-Object { $_.FullName }
& $d8 --lib $platform --min-api 28 --output $dex $classFiles
if ($LASTEXITCODE -ne 0) { throw "d8 failed" }

Write-Host "[5/7] add classes.dex + zipalign"
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($unsigned, "Update")
$old = $zip.GetEntry("classes.dex")
if ($old) { $old.Delete() }
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
    $zip, (Join-Path $dex "classes.dex"), "classes.dex",
    [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
$zip.Dispose()
& $zipalign -f 4 $unsigned $aligned
if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

Write-Host "[6/7] signing"
if (-not (Test-Path $ks)) {
    & $keytool -genkeypair -keystore $ks -storepass $ksPass -keypass $ksPass `
        -alias gemini -keyalg RSA -keysize 2048 -validity 10000 `
        -dname "CN=Station Gemini, OU=Home, O=Home, L=Home, ST=Home, C=RU"
    if ($LASTEXITCODE -ne 0) { throw "keytool failed" }
}
& $apksigner sign --ks $ks --ks-pass "pass:$ksPass" --key-pass "pass:$ksPass" --out $apk $aligned
if ($LASTEXITCODE -ne 0) { throw "apksigner sign failed" }

Write-Host "[7/7] verify"
& $apksigner verify --print-certs $apk
if ($LASTEXITCODE -ne 0) { throw "apksigner verify failed" }

$size = (Get-Item $apk).Length
Write-Host ""
Write-Host ("APK ready: {0} ({1:N0} bytes)" -f $apk, $size)
