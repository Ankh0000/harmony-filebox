[CmdletBinding()]
param(
    [string]$InputHap = 'entry\build\default\outputs\default\entry-default-unsigned.hap',
    [string]$OutputHap = 'entry\build\default\outputs\default\entry-default-signed.hap',
    [string]$SdkHome = $env:OHOS_BASE_SDK_HOME
)

# 用 OpenHarmony SDK 自带的公开调试密钥给 HAP 签名。
# Profile 里的 device-ids 留空，签名结果不绑定本机，换到评审设备上同样能装。
# DevEco 的图形界面自动签名会把当前连接设备的 UDID 写进 Profile，产物换设备即失效，
# 所以这里用脚本签名保证可移植性。

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $SdkHome) { $SdkHome = 'D:\OpenHarmonySDK' }

$sdkLib = Join-Path $SdkHome '26.0.0\toolchains\lib'
$signTool = Join-Path $sdkLib 'hap-sign-tool.jar'
$store = Join-Path $sdkLib 'OpenHarmony.p12'
$profileCert = Join-Path $sdkLib 'OpenHarmonyProfileDebug.pem'
$template = Join-Path $sdkLib 'UnsgnedDebugProfileTemplate.json'

# 公开调试密钥的默认口令，随 SDK 分发，不是私有凭据。
$storePassword = '123456'

$java = (Get-Command java -ErrorAction SilentlyContinue)?.Source
if (-not $java) { $java = 'D:\DevEco Studio\jbr\bin\java.exe' }
if (-not (Test-Path -LiteralPath $java)) { throw '找不到 java，请先安装 JDK 或指定 DevEco 自带的 jbr。' }

foreach ($required in @($signTool, $store, $profileCert, $template)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "缺少签名材料：$required" }
}

$inputPath = Join-Path $projectRoot $InputHap
$outputPath = Join-Path $projectRoot $OutputHap
if (-not (Test-Path -LiteralPath $inputPath)) { throw "找不到未签名 HAP：$inputPath" }

# 统一封装外部命令，失败时把工具原始输出带上，方便定位。
function Invoke-Tool {
    param([string]$Step, [string]$FilePath, [string[]]$Arguments)
    $log = & $FilePath @Arguments 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        throw "$Step 失败（退出码 $LASTEXITCODE）`n$log"
    }
    return $log
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($inputPath)
try {
    $entry = $archive.GetEntry('module.json')
    if (-not $entry) { throw 'HAP 缺少 module.json。' }
    $reader = [IO.StreamReader]::new($entry.Open())
    try { $app = ($reader.ReadToEnd() | ConvertFrom-Json).app } finally { $reader.Dispose() }
} finally { $archive.Dispose() }

$work = Join-Path $projectRoot ('.signing-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$profile = Join-Path $work 'profile.json'
$signedProfile = Join-Path $work 'profile.p7b'

try {
    $data = Get-Content -Raw -Encoding UTF8 -LiteralPath $template | ConvertFrom-Json
    $data.'bundle-info'.'bundle-name' = [string]$app.bundleName
    # 关键：不写任何设备 ID，Profile 对所有设备生效。
    $data.'debug-info'.'device-ids' = @()
    # 模板自带的有效期到 2024 年就过期了，这里换成从当前时间起 5 年。
    $now = [int][double]::Parse((Get-Date -UFormat %s))
    $data.validity.'not-before' = $now - 86400
    $data.validity.'not-after' = $now + 5 * 365 * 86400
    $data | ConvertTo-Json -Depth 14 | Set-Content -LiteralPath $profile -Encoding utf8 -NoNewline

    Invoke-Tool 'Profile 签名' $java @(
        '-jar', $signTool, 'sign-profile', '-mode', 'localSign',
        '-keyAlias', 'OpenHarmony Application Profile Debug', '-keyPwd', $storePassword,
        '-profileCertFile', $profileCert, '-inFile', $profile, '-signAlg', 'SHA256withECDSA',
        '-keystoreFile', $store, '-keystorePwd', $storePassword, '-outFile', $signedProfile
    ) | Out-Null

    # 应用证书必须是完整证书链：根证书 → 应用 CA → 应用证书，顺序不能反，
    # 且各段的签发者/主体字符串要逐字一致，否则签名工具会拒绝。
    # SDK 的 p12 里「应用私钥」只配了一张自签名证书，用 hap-sign-tool 重新签发一张
    # 又会因为主体字段顺序与 p12 里的 CA 证书不一致而校验失败，
    # 所以这里直接用随仓库提交的应用证书链（只有公开证书，不含私钥，
    # 其公钥与 p12 中的应用私钥是一对）。
    $appCert = Join-Path $PSScriptRoot 'signing\OpenHarmonyApplication.pem'
    if (-not (Test-Path -LiteralPath $appCert)) { throw "缺少应用证书链：$appCert" }

    Invoke-Tool 'HAP 签名' $java @(
        '-jar', $signTool, 'sign-app', '-mode', 'localSign',
        '-keyAlias', 'OpenHarmony Application Release', '-keyPwd', $storePassword,
        '-appCertFile', $appCert, '-profileFile', $signedProfile, '-inFile', $inputPath,
        '-signAlg', 'SHA256withECDSA', '-keystoreFile', $store, '-keystorePwd', $storePassword,
        '-outFile', $outputPath, '-compatibleVersion', ([string][int]$app.minAPIVersion)
    ) | Out-Null

    Get-Item -LiteralPath $outputPath | Select-Object FullName, Length
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
