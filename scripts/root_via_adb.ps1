#Requires -Version 5.1
<#
  RK3288 一键 ROOT 脚本（Windows 电脑端运行，通过 adb 操作已连接的开发板）
  用法: powershell -ExecutionPolicy Bypass -File scripts\root_via_adb.ps1
#>
$ErrorActionPreference = 'Stop'

$ScriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoDir    = Split-Path -Parent $ScriptDir
$RootTar    = Join-Path $RepoDir 'root.tar'
$QuickRoot  = Join-Path $RepoDir 'device\quick_root.sh'
$Adb        = if ($env:ADB) { $env:ADB } else { 'adb' }

function Die([string]$msg) { Write-Host "错误: $msg" -ForegroundColor Red; exit 1 }

if (-not (Get-Command $Adb -ErrorAction SilentlyContinue)) {
    Die "找不到 adb，请先安装 Android platform-tools 并把 adb 加入 PATH"
}
if (-not (Test-Path -LiteralPath $RootTar))   { Die "缺少 $RootTar" }
if (-not (Test-Path -LiteralPath $QuickRoot)) { Die "缺少 $QuickRoot" }

Write-Host "[1/8] 等待设备连接..."
& $Adb wait-for-device
$state = (& $Adb get-state) -join ''
if ($state -notmatch 'device') { Die "设备未就绪，请检查 USB 连接并确认已授权 USB 调试" }

Write-Host "[2/8] 设备信息:"
Write-Host ("    型号: " + ((& $Adb shell 'getprop ro.product.model') -join ''))
Write-Host ("    Android: " + ((& $Adb shell 'getprop ro.build.version.release') -join ''))

Write-Host "[3/8] 重新挂载 /system 为可写..."
$ErrorActionPreference = 'Continue'
& $Adb remount | Out-Null
$remountOk = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = 'Stop'
if (-not $remountOk) {
    Write-Host "    adb remount 直接失败，尝试 adb root 后重试..."
    & $Adb root | Out-Null
    & $Adb wait-for-device
    & $Adb remount | Out-Null
    if ($LASTEXITCODE -ne 0) { Die "adb remount 失败：固件不允许 remount，无法继续（需先确认开发板固件支持）" }
}
& $Adb shell 'mkdir -p /system/usr' | Out-Null

Write-Host "[4/8] 推送 root.tar 与 quick_root.sh 到 /system/usr/ ..."
& $Adb push $RootTar /system/usr/root.tar
& $Adb push $QuickRoot /system/usr/quick_root.sh

Write-Host "[5/8] 在设备上执行 quick_root.sh（安装 su/daemonsu/Superuser 并自动重启）..."
$ErrorActionPreference = 'Continue'
& $Adb shell 'cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh' | Out-Null
$ErrorActionPreference = 'Stop'

Write-Host "[6/8] 等待设备重启并重新连接..."
& $Adb wait-for-device
Start-Sleep -Seconds 5

Write-Host "[7/8] 验证 root 文件:"
& $Adb shell 'ls -l /system/xbin/su /system/xbin/daemonsu /system/priv-app/Superuser.apk'
& $Adb shell 'ps | grep daemonsu | grep -v grep'

Write-Host "[8/8] 验证 su 可执行（首次可能弹出 Superuser 授权窗口，请在设备屏幕上点 允许）..."
$idOut = (& $Adb shell 'su -c id' 2>$null) -join ''
if ($idOut -match 'uid=0') {
    Write-Host ("ROOT 成功: " + $idOut)
} else {
    Write-Host "su 暂未返回 uid=0：请在设备屏幕上查看 Superuser 授权弹窗并点 允许，然后重试: adb shell `"su -c id`""
}

Write-Host "清理临时推送文件..."
& $Adb remount | Out-Null
if ($LASTEXITCODE -eq 0) { & $Adb shell 'rm -f /system/usr/root.tar /system/usr/quick_root.sh' | Out-Null }

Write-Host "完成。"
