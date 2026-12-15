param(
    [string]$OutputZip = '',
    [switch]$KeepStaging
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($OutputZip)) {
    $OutputZip = Join-Path $projectRoot 'FileFlow-1.0.0-submission.zip'
}
$stagingBase = Join-Path $projectRoot '.submission-tmp'
$stagingRoot = Join-Path $stagingBase 'FileFlow-1.0.0'

if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'artifacts\FileFlow-1.0.0-unsigned.hap'))) {
    throw 'Missing unsigned HAP artifact. Run scripts/build-hap.ps1 first.'
}
if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'artifacts\FileFlow-1.0.0-signed-test.hap'))) {
    throw 'Missing signed test HAP artifact. Run scripts/sign-hap.ps1 first.'
}
if (Test-Path -LiteralPath $stagingBase) {
    # This is a script-owned scratch directory inside the project; resolve and
    # verify it before removing it.
    $resolved = (Resolve-Path -LiteralPath $stagingBase).Path
    $expected = [System.IO.Path]::GetFullPath($stagingBase)
    if ($resolved -ne $expected -or -not $resolved.StartsWith($projectRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to clean unexpected staging path: $resolved"
    }
    Remove-Item -LiteralPath $stagingBase -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $stagingRoot | Out-Null

function Copy-ProjectFile {
    param([string]$RelativePath)
    $source = Join-Path $projectRoot $RelativePath
    if (-not (Test-Path -LiteralPath $source)) {
        throw "Required file missing: $source"
    }
    $destination = Join-Path $stagingRoot $RelativePath
    $destinationDirectory = Split-Path -Parent $destination
    New-Item -ItemType Directory -Force -Path $destinationDirectory | Out-Null
    Copy-Item -LiteralPath $source -Destination $destination -Recurse -Force
}

# Top-level project files
$topFiles = @(
    'README.md', 'LICENSE', 'NOTICE', '.gitignore', '.npmrc',
    'build-profile.json5', 'oh-package.json5', 'hvigorfile.ts',
    'hvigorw', 'hvigorw.bat'
)
foreach ($relative in $topFiles) {
    Copy-ProjectFile -RelativePath $relative
}

# Hvigor wrapper directory
New-Item -ItemType Directory -Force -Path (Join-Path $stagingRoot 'hvigor') | Out-Null
Copy-Item -LiteralPath (Join-Path $projectRoot 'hvigor\hvigor-wrapper.js') `
    -Destination (Join-Path $stagingRoot 'hvigor\hvigor-wrapper.js') -Force
Copy-Item -LiteralPath (Join-Path $projectRoot 'hvigor\hvigor-config.json5') `
    -Destination (Join-Path $stagingRoot 'hvigor\hvigor-config.json5') -Force

# AppScope and entry source (exclude build outputs, oh_modules, .preview)
Copy-ProjectFile -RelativePath 'AppScope'
Copy-ProjectFile -RelativePath 'entry\build-profile.json5'
Copy-ProjectFile -RelativePath 'entry\oh-package.json5'
Copy-ProjectFile -RelativePath 'entry\hvigorfile.ts'

$entryInclude = @(
    'entry\src\main\module.json5',
    'entry\src\main\ets',
    'entry\src\main\resources'
)
foreach ($relative in $entryInclude) {
    Copy-ProjectFile -RelativePath $relative
}

# Documentation, tests, scripts, and final HAPs
Copy-ProjectFile -RelativePath 'docs'
Copy-ProjectFile -RelativePath 'scripts'

New-Item -ItemType Directory -Force -Path (Join-Path $stagingRoot 'tests') | Out-Null
foreach ($relative in @(
    'tests\package.json', 'tests\package-lock.json', 'tests\tsconfig.json',
    'tests\node-adapter.js', 'tests\core.test.js'
)) {
    Copy-ProjectFile -RelativePath $relative
}

New-Item -ItemType Directory -Force -Path (Join-Path $stagingRoot 'artifacts') | Out-Null
foreach ($relative in @(
    'artifacts\FileFlow-1.0.0-unsigned.hap',
    'artifacts\FileFlow-1.0.0-signed-test.hap'
)) {
    Copy-ProjectFile -RelativePath $relative
}

# Sanity checks: no grading/runtime caches or private signing materials.
$forbidden = Get-ChildItem -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue |
    Where-Object {
        $_.FullName -match '\\node_modules\\' -or
        $_.FullName -match '\\build\\' -or
        $_.FullName -match '\\\.git\\' -or
        $_.FullName -match '\\artifacts\\signing\\' -or
        $_.Name -match '\.(p12|p7b|cer|pem|key)$'
    }
if ($forbidden) {
    $forbidden | ForEach-Object { Write-Output "Forbidden staged path: $($_.FullName)" }
    throw 'Staging contains forbidden build or signing material.'
}

if (Test-Path -LiteralPath $OutputZip) {
    Remove-Item -LiteralPath $OutputZip -Force
}
Compress-Archive -Path $stagingRoot -DestinationPath $OutputZip -CompressionLevel Optimal
$zipItem = Get-Item -LiteralPath $OutputZip
$zipHash = (Get-FileHash -LiteralPath $OutputZip -Algorithm SHA256).Hash.ToLowerInvariant()
$fileCount = (Get-ChildItem -LiteralPath $stagingRoot -Recurse -File -Force | Measure-Object).Count

if (-not $KeepStaging) {
    Remove-Item -LiteralPath $stagingBase -Recurse -Force
}

Write-Output "SUBMISSION_ZIP_OK path=$($zipItem.FullName) size=$($zipItem.Length) files=$fileCount sha256=$zipHash"
