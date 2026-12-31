#!/usr/bin/env bash
# RK3288 一键 ROOT 脚本（静默模式：su 直接授权，不弹授权窗口）
# 电脑端运行，通过 adb 操作已连接的开发板（USB 或网络 adb 均可）
# 用法: bash scripts/root_via_adb.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_TAR="$REPO_DIR/root.tar"
QUICK_ROOT_SH="$REPO_DIR/device/quick_root.sh"
ADB="${ADB:-adb}"

die() { echo "错误: $*" >&2; exit 1; }

command -v "$ADB" >/dev/null 2>&1 || die "找不到 adb，请先安装 Android platform-tools 并把 adb 加入 PATH"
[ -f "$ROOT_TAR" ] || die "缺少 $ROOT_TAR"
[ -f "$QUICK_ROOT_SH" ] || die "缺少 $QUICK_ROOT_SH"

echo "[1/8] 等待设备连接（USB 或先执行 adb connect <IP>:5555）..."
"$ADB" wait-for-device
"$ADB" get-state | grep -q '^device$' || die "设备未就绪，请检查 USB/网络连接并确认已授权 USB 调试"

echo "[2/8] 设备信息:"
"$ADB" shell 'getprop ro.product.model' | tr -d '\r' | sed 's/^/    型号: /' || true
"$ADB" shell 'getprop ro.build.version.release' | tr -d '\r' | sed 's/^/    Android: /' || true

echo "[3/8] 尝试 adb root 并重新挂载 /system 为可写..."
"$ADB" root >/dev/null 2>&1 || true
"$ADB" wait-for-device
"$ADB" remount || die "adb remount 失败：固件不允许 remount，无法继续（需先确认开发板固件支持）"
"$ADB" shell 'mkdir -p /system/usr'

echo "[4/8] 推送 root.tar 与 quick_root.sh（静默版）到 /system/usr/ ..."
"$ADB" push "$ROOT_TAR" /system/usr/root.tar
"$ADB" push "$QUICK_ROOT_SH" /system/usr/quick_root.sh

echo "[5/8] 在设备上执行 quick_root.sh（安装 su/daemonsu，Superuser.apk 仅留 .bak，自动重启）..."
"$ADB" shell 'cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh' || true

echo "[6/8] 等待设备重启并重新连接..."
"$ADB" wait-for-device
sleep 5

echo "[7/8] 验证 root 文件与静默状态:"
"$ADB" shell 'ls -l /system/xbin/su /system/xbin/daemonsu /system/priv-app/Superuser.apk.bak' || true
"$ADB" shell 'ps | grep daemonsu | grep -v grep' || true
# 静默模式：不允许存在生效中的 Superuser.apk / 已安装的 Superuser 包
if "$ADB" shell 'ls /system/priv-app/Superuser.apk /system/app/Superuser.apk 2>/dev/null' | grep -q 'apk'; then
  echo "    检测到生效中的 Superuser.apk，按静默模式移除..."
  "$ADB" remount >/dev/null 2>&1 || true
  "$ADB" shell 'rm -f /system/priv-app/Superuser.apk /system/app/Superuser.apk'
fi
"$ADB" shell 'pm uninstall eu.chainfire.supersu' >/dev/null 2>&1 || true

echo "[8/8] 验证静默 root（su 直接返回 uid=0，全程不应出现任何授权弹窗）..."
ID_OUT="$("$ADB" shell 'su -c id' 2>/dev/null | tr -d '\r')"
if echo "$ID_OUT" | grep -q 'uid=0'; then
  echo "    静默 root 成功: $ID_OUT"
else
  echo "    su 未返回 uid=0：检查 /system/xbin/daemonsu 是否在运行，以及是否有 Superuser 管理器在拦截请求"
fi

echo "清理临时推送文件..."
"$ADB" remount >/dev/null 2>&1 && "$ADB" shell 'rm -f /system/usr/root.tar /system/usr/quick_root.sh' >/dev/null 2>&1 || true

echo "完成。"
