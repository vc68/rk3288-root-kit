#!/usr/bin/env bash
# RK3288 一键 ROOT 脚本（电脑端运行，通过 adb 操作已连接的开发板）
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

echo "[1/8] 等待设备连接..."
"$ADB" wait-for-device
"$ADB" get-state | grep -q '^device$' || die "设备未就绪，请检查 USB 连接并确认已授权 USB 调试"

echo "[2/8] 设备信息:"
"$ADB" shell 'getprop ro.product.model' | tr -d '\r' | sed 's/^/    型号: /' || true
"$ADB" shell 'getprop ro.build.version.release' | tr -d '\r' | sed 's/^/    Android: /' || true

echo "[3/8] 重新挂载 /system 为可写..."
if ! "$ADB" remount; then
  echo "    adb remount 直接失败，尝试 adb root 后重试..."
  "$ADB" root || true
  "$ADB" wait-for-device
  "$ADB" remount || die "adb remount 失败：固件不允许 remount，无法继续（需先确认开发板固件支持）"
fi
"$ADB" shell 'mkdir -p /system/usr'

echo "[4/8] 推送 root.tar 与 quick_root.sh 到 /system/usr/ ..."
"$ADB" push "$ROOT_TAR" /system/usr/root.tar
"$ADB" push "$QUICK_ROOT_SH" /system/usr/quick_root.sh

echo "[5/8] 在设备上执行 quick_root.sh（安装 su/daemonsu/Superuser 并自动重启）..."
"$ADB" shell 'cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh' || true

echo "[6/8] 等待设备重启并重新连接..."
"$ADB" wait-for-device
sleep 5

echo "[7/8] 验证 root 文件:"
"$ADB" shell 'ls -l /system/xbin/su /system/xbin/daemonsu /system/priv-app/Superuser.apk' || true
"$ADB" shell 'ps | grep daemonsu | grep -v grep' || true

echo "[8/8] 验证 su 可执行（首次可能弹出 Superuser 授权窗口，请在设备屏幕上点 允许）..."
if "$ADB" shell 'su -c id' 2>/dev/null | grep -q 'uid=0'; then
  echo "ROOT 成功: $("$ADB" shell 'su -c id' | tr -d '\r')"
else
  echo "su 暂未返回 uid=0：请在设备屏幕上查看 Superuser 授权弹窗并点 允许，然后重试: adb shell 'su -c id'"
fi

echo "清理临时推送文件..."
"$ADB" remount >/dev/null 2>&1 && "$ADB" shell 'rm -f /system/usr/root.tar /system/usr/quick_root.sh' >/dev/null 2>&1 || true

echo "完成。"
