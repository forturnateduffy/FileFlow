param(
    [string]$SdkRoot = 'E:\HarmonyCompetition\Tools\openharmony-sdk\12',
    [string]$UnsignedHap = '',
    [string]$SignedHap = '',
    [string]$DeviceUdid = '0000000000000000000000000000000000000000000000000000000000000000',
    [string]$BundleName = 'com.fileflow.smartmanager',
    [string]$StorePassword = $env:OPENHARMONY_TEST_KEYSTORE_PASSWORD
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($UnsignedHap)) {
    $UnsignedHap = Join-Path $projectRoot 'entry\build\default\outputs\default\entry-default-unsigned.hap'
}
$artifactsDir = Join-Path $projectRoot 'artifacts'
if (-not (Test-Path -LiteralPath $artifactsDir)) {
    New-Item -ItemType Directory -Force -Path $artifactsDir | Out-Null
}
if ([string]::IsNullOrWhiteSpace($SignedHap)) {
    $SignedHap = Join-Path $artifactsDir 'FileFlow-1.0.0-signed-test.hap'
}
$signingDir = Join-Path $artifactsDir 'signing'
New-Item -ItemType Directory -Force -Path $signingDir | Out-Null

$libDir = Join-Path $SdkRoot 'toolchains\lib'
$signTool = Join-Path $libDir 'hap-sign-tool.jar'
$keystore = Join-Path $libDir 'OpenHarmony.p12'
$profileCert = Join-Path $libDir 'OpenHarmonyProfileDebug.pem'
$profileTemplate = Join-Path $libDir 'UnsgnedDebugProfileTemplate.json'

# The SDK includes a public test keystore. Its password is still supplied from
# the environment or a parameter instead of being stored in this repository.
if ([string]::IsNullOrWhiteSpace($StorePassword)) {
    throw 'StorePassword is required. Set OPENHARMONY_TEST_KEYSTORE_PASSWORD to the public OpenHarmony SDK test keystore password, or pass -StorePassword.'
}

$javaHome = $env:JAVA_HOME
$java = 'java.exe'
$keytool = 'keytool.exe'
if (-not [string]::IsNullOrWhiteSpace($javaHome)) {
    $candidateJava = Join-Path $javaHome 'bin\java.exe'
    $candidateKeytool = Join-Path $javaHome 'bin\keytool.exe'
    if (Test-Path -LiteralPath $candidateJava) { $java = $candidateJava }
    if (Test-Path -LiteralPath $candidateKeytool) { $keytool = $candidateKeytool }
}

foreach ($required in @($signTool, $keystore, $profileCert, $profileTemplate, $UnsignedHap, $java, $keytool)) {
    if (-not (Test-Path -LiteralPath $required)) {
        throw "Required signing input is missing: $required"
    }
}

function Invoke-Native {
    param([string]$FilePath, [string[]]$Arguments, [string]$Step)
    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Step failed with exit code $LASTEXITCODE"
    }
}

$appCaCert = Join-Path $signingDir 'openharmony-app-ca.cer'
$rootCaCert = Join-Path $signingDir 'openharmony-root-ca.cer'
$appCertChain = Join-Path $signingDir 'FileFlow-test-app-cert-chain.pem'
$profileJson = Join-Path $signingDir 'FileFlow-debug-profile.json'
$profileP7b = Join-Path $signingDir 'FileFlow-debug-profile.p7b'
$verifiedChain = Join-Path $signingDir 'verified-cert-chain.cer'
$verifiedProfile = Join-Path $signingDir 'verified-profile.p7b'

Write-Output '1/5 Export OpenHarmony test CA certificates'
Invoke-Native -FilePath $keytool -Arguments @(
    '-exportcert', '-alias', 'cacert', '-keystore', $keystore,
    '-storetype', 'PKCS12', '-storepass', $storePassword, '-file', $appCaCert
) -Step 'export app CA'
Invoke-Native -FilePath $keytool -Arguments @(
    '-exportcert', '-alias', 'rootcacert', '-keystore', $keystore,
    '-storetype', 'PKCS12', '-storepass', $storePassword, '-file', $rootCaCert
) -Step 'export root CA'

Write-Output '2/5 Generate an application certificate chain for the test key'
if (Test-Path -LiteralPath $appCertChain) { Remove-Item -LiteralPath $appCertChain -Force }
Invoke-Native -FilePath $java -Arguments @(
    '-jar', $signTool, 'generate-app-cert',
    '-keyAlias', 'openharmony application release',
    '-keyPwd', $storePassword,
    '-issuer', 'C=CN,O=OpenHarmony,OU=OpenHarmony Team,CN=OpenHarmony Application CA',
    '-issuerKeyAlias', 'openharmony application ca',
    '-issuerKeyPwd', $storePassword,
    '-subject', 'C=CN,O=OpenHarmony,OU=OpenHarmony Team,CN=OpenHarmony Application Release',
    '-validity', '365',
    '-signAlg', 'SHA256withECDSA',
    '-rootCaCertFile', $rootCaCert,
    '-subCaCertFile', $appCaCert,
    '-keystoreFile', $keystore,
    '-keystorePwd', $storePassword,
    '-issuerKeystoreFile', $keystore,
    '-issuerKeystorePwd', $storePassword,
    '-outForm', 'certChain',
    '-outFile', $appCertChain
) -Step 'generate app certificate chain'

Write-Output '3/5 Build and sign the debug profile JSON'
$profile = Get-Content -LiteralPath $profileTemplate -Raw | ConvertFrom-Json
$now = [int64][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$profile.validity.'not-before' = $now - 3600
$profile.validity.'not-after' = $now + 90 * 24 * 60 * 60
$profile.uuid = [guid]::NewGuid().ToString()
$profile.'bundle-info'.'bundle-name' = $BundleName
$profile.'debug-info'.'device-ids' = @($DeviceUdid)
$profile.'debug-info'.'device-id-type' = 'udid'
$chainText = Get-Content -LiteralPath $appCertChain -Raw
$leafMatch = [regex]::Match($chainText, '-----BEGIN CERTIFICATE-----[\s\S]*?-----END CERTIFICATE-----')
if (-not $leafMatch.Success) {
    throw 'Could not extract leaf certificate from the generated app cert chain.'
}
$profile.'bundle-info'.'development-certificate' = $leafMatch.Value + "`n"
$profile | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $profileJson -Encoding utf8
if (Test-Path -LiteralPath $profileP7b) { Remove-Item -LiteralPath $profileP7b -Force }
Invoke-Native -FilePath $java -Arguments @(
    '-jar', $signTool, 'sign-profile',
    '-mode', 'localSign',
    '-keyAlias', 'openharmony application profile debug',
    '-keyPwd', $storePassword,
    '-profileCertFile', $profileCert,
    '-inFile', $profileJson,
    '-signAlg', 'SHA256withECDSA',
    '-keystoreFile', $keystore,
    '-keystorePwd', $storePassword,
    '-outFile', $profileP7b
) -Step 'sign profile'

Write-Output '4/5 Sign the HAP'
if (Test-Path -LiteralPath $SignedHap) { Remove-Item -LiteralPath $SignedHap -Force }
Invoke-Native -FilePath $java -Arguments @(
    '-jar', $signTool, 'sign-app',
    '-mode', 'localSign',
    '-keyAlias', 'openharmony application release',
    '-keyPwd', $storePassword,
    '-appCertFile', $appCertChain,
    '-profileFile', $profileP7b,
    '-inFile', $UnsignedHap,
    '-signAlg', 'SHA256withECDSA',
    '-keystoreFile', $keystore,
    '-keystorePwd', $storePassword,
    '-outFile', $SignedHap,
    '-compatibleVersion', '6',
    '-signCode', '1'
) -Step 'sign HAP'

Write-Output '5/5 Verify the signed HAP'
Invoke-Native -FilePath $java -Arguments @(
    '-jar', $signTool, 'verify-app',
    '-inFile', $SignedHap,
    '-outCertChain', $verifiedChain,
    '-outProfile', $verifiedProfile
) -Step 'verify signed HAP'

$item = Get-Item -LiteralPath $SignedHap
$hash = (Get-FileHash -LiteralPath $SignedHap -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output "SIGNED_HAP_OK path=$($item.FullName) size=$($item.Length) sha256=$hash"
Write-Output "Profile device UDID placeholder: $DeviceUdid"
