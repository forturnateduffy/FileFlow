param(
    [string]$NodeHome = '',
    [string]$SdkBaseHome = '',
    [string]$BuildMode = 'debug',
    [switch]$Clean
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$toolsRoot = Join-Path (Split-Path -Parent $projectRoot) 'Tools'

if ([string]::IsNullOrWhiteSpace($NodeHome)) {
    if ($env:NODE_HOME -and (Test-Path -LiteralPath (Join-Path $env:NODE_HOME 'node.exe'))) {
        $NodeHome = $env:NODE_HOME
    } else {
        $candidate = Join-Path $toolsRoot 'node18-19\node-v18.19.0-win-x64'
        if (Test-Path -LiteralPath (Join-Path $candidate 'node.exe')) {
            $NodeHome = $candidate
        }
    }
}
if ([string]::IsNullOrWhiteSpace($SdkBaseHome)) {
    if ($env:OHOS_BASE_SDK_HOME -and (Test-Path -LiteralPath (Join-Path $env:OHOS_BASE_SDK_HOME '12\toolchains'))) {
        $SdkBaseHome = $env:OHOS_BASE_SDK_HOME
    } else {
        $candidate = Join-Path $toolsRoot 'openharmony-sdk'
        if (Test-Path -LiteralPath (Join-Path $candidate '12\toolchains')) {
            $SdkBaseHome = $candidate
        }
    }
}

if ([string]::IsNullOrWhiteSpace($NodeHome) -or -not (Test-Path -LiteralPath (Join-Path $NodeHome 'node.exe'))) {
    throw 'Node.js 18.19.0 was not found. Pass -NodeHome or set NODE_HOME. Hvigor 3.0.2 wrapper on Windows needs the pre-18.20 Node.js .cmd spawning behavior.'
}
if ([string]::IsNullOrWhiteSpace($SdkBaseHome) -or -not (Test-Path -LiteralPath (Join-Path $SdkBaseHome '12\toolchains'))) {
    throw 'OpenHarmony SDK was not found. Pass -SdkBaseHome pointing to the folder that contains the "12" SDK directory, or set OHOS_BASE_SDK_HOME.'
}
if ($BuildMode -ne 'debug' -and $BuildMode -ne 'release') {
    throw "Unsupported BuildMode: $BuildMode"
}

$env:NODE_HOME = $NodeHome
$env:Path = "$NodeHome;$env:Path"
$env:OHOS_BASE_SDK_HOME = $SdkBaseHome
$env:NPM_CONFIG_USERCONFIG = Join-Path $projectRoot '.npmrc'

$artifactsDir = Join-Path $projectRoot 'artifacts'
New-Item -ItemType Directory -Force -Path $artifactsDir | Out-Null
$buildLog = Join-Path $artifactsDir 'build.log'
Set-Location -LiteralPath $projectRoot

if ($Clean) {
    Write-Output 'Running hvigor clean...'
    & .\hvigorw.bat clean --no-daemon 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "hvigor clean failed with exit code $LASTEXITCODE"
    }
}

Write-Output "Building HAP (mode=$BuildMode)..."
& .\hvigorw.bat assembleHap --mode module -p product=default -p buildMode=$BuildMode --no-daemon 2>&1 |
    Tee-Object -FilePath $buildLog | Out-Host
if ($LASTEXITCODE -ne 0) {
    throw "HAP build failed with exit code $LASTEXITCODE. See $buildLog"
}

$unsignedSource = Join-Path $projectRoot 'entry\build\default\outputs\default\entry-default-unsigned.hap'
if (-not (Test-Path -LiteralPath $unsignedSource)) {
    throw "Build reported success but $unsignedSource is missing."
}
$unsignedArtifact = Join-Path $artifactsDir 'FileFlow-1.0.0-unsigned.hap'
Copy-Item -LiteralPath $unsignedSource -Destination $unsignedArtifact -Force
$item = Get-Item -LiteralPath $unsignedArtifact
$hash = (Get-FileHash -LiteralPath $unsignedArtifact -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output "BUILD_OK hap=$unsignedArtifact size=$($item.Length) sha256=$hash"
