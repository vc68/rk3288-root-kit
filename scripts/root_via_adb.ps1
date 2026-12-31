#Requires -Version 5.1
<#
  RK3288 一键 ROOT 脚本（静默模式：su 直接授权，不弹授权窗口）
  Windows 电脑端运行，通过 adb 操作已连接的开发板（USB 或网络 adb 均可）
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

Write-Host "[1/8] 等待设备连接（USB 或先执行 adb connect <IP>:5555）..."
& $Adb wait-for-device
$state = (& $Adb get-state) -join ''
if ($state -notmatch 'device') { Die "设备未就绪，请检查 USB/网络连接并确认已授权 USB 调试" }

Write-Host "[2/8] 设备信息:"
Write-Host ("    型号: " + ((& $Adb shell 'getprop ro.product.model') -join ''))
Write-Host ("    Android: " + ((& $Adb shell 'getprop ro.build.version.release') -join ''))

Write-Host "[3/8] 尝试 adb root 并重新挂载 /system 为可写..."
$ErrorActionPreference = 'Continue'
& $Adb root | Out-Null
& $Adb wait-for-device
& $Adb remount | Out-Null
$remountOk = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = 'Stop'
if (-not $remountOk) { Die "adb remount 失败：固件不允许 remount，无法继续（需先确认开发板固件支持）" }
& $Adb shell 'mkdir -p /system/usr' | Out-Null

Write-Host "[4/8] 推送 root.tar 与 quick_root.sh（静默版）到 /system/usr/ ..."
& $Adb push $RootTar /system/usr/root.tar
& $Adb push $QuickRoot /system/usr/quick_root.sh

Write-Host "[5/8] 在设备上执行 quick_root.sh（安装 su/daemonsu，Superuser.apk 仅留 .bak，自动重启）..."
$ErrorActionPreference = 'Continue'
& $Adb shell 'cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh' | Out-Null
$ErrorActionPreference = 'Stop'

Write-Host "[6/8] 等待设备重启并重新连接..."
& $Adb wait-for-device
Start-Sleep -Seconds 5

Write-Host "[7/8] 验证 root 文件与静默状态:"
& $Adb shell 'ls -l /system/xbin/su /system/xbin/daemonsu /system/priv-app/Superuser.apk.bak'
& $Adb shell 'ps | grep daemonsu | grep -v grep'

# 静默模式：不允许存在生效中的 Superuser.apk / 已安装的 Superuser 包
$ErrorActionPreference = 'Continue'
$active = (& $Adb shell 'ls /system/priv-app/Superuser.apk /system/app/Superuser.apk 2>/dev/null') -join ''
if ($active -match 'apk') {
    Write-Host "    检测到生效中的 Superuser.apk，按静默模式移除..."
    & $Adb remount | Out-Null
    & $Adb shell 'rm -f /system/priv-app/Superuser.apk /system/app/Superuser.apk' | Out-Null
}
& $Adb shell 'pm uninstall eu.chainfire.supersu' | Out-Null
$ErrorActionPreference = 'Stop'

Write-Host "[8/8] 验证静默 root（su 直接返回 uid=0，全程不应出现任何授权弹窗）..."
$ErrorActionPreference = 'Continue'
$idOut = (& $Adb shell 'su -c id' 2>$null) -join ''
$ErrorActionPreference = 'Stop'
if ($idOut -match 'uid=0') {
    Write-Host ("    静默 root 成功: " + $idOut)
} else {
    Write-Host "    su 未返回 uid=0：检查 /system/xbin/daemonsu 是否在运行，以及是否有 Superuser 管理器在拦截请求"
}

Write-Host "清理临时推送文件..."
& $Adb remount | Out-Null
if ($LASTEXITCODE -eq 0) { & $Adb shell 'rm -f /system/usr/root.tar /system/usr/quick_root.sh' | Out-Null }

Write-Host "完成。"
