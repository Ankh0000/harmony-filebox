[CmdletBinding()]
param(
    [string]$DevEcoHome = 'D:\DevEco Studio',
    [string]$SdkHome = $env:OHOS_BASE_SDK_HOME
)

# 一条命令完成「编译 → 签名」，产物是换设备也能安装的 entry-default-signed.hap。
# 编译用 DevEco 自带的 hvigor 和 JDK，不需要打开图形界面。

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $SdkHome) { $SdkHome = 'D:\OpenHarmonySDK' }

$node = Join-Path $DevEcoHome 'tools\node\node.exe'
$hvigor = Join-Path $DevEcoHome 'tools\hvigor\bin\hvigorw.js'
if (-not (Test-Path -LiteralPath $node)) { throw "找不到 DevEco 自带的 Node：$node" }
if (-not (Test-Path -LiteralPath $hvigor)) { throw "找不到 hvigor：$hvigor" }

$env:JAVA_HOME = Join-Path $DevEcoHome 'jbr'
$env:OHOS_BASE_SDK_HOME = $SdkHome
$env:Path = (Join-Path $DevEcoHome 'tools\node') + ';' + $env:Path

Push-Location $projectRoot
try {
    & $node $hvigor --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
    if ($LASTEXITCODE -ne 0) { throw '编译失败。' }
} finally {
    Pop-Location
}

& (Join-Path $PSScriptRoot 'sign-hap.ps1') -SdkHome $SdkHome
if ($LASTEXITCODE -ne 0) { throw '签名失败。' }

$hap = Join-Path $projectRoot 'entry\build\default\outputs\default\entry-default-signed.hap'
Write-Host "完成：$hap"
