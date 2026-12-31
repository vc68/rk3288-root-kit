# RK3288 开发板一键 ROOT 工具包

适用于 **RK3288 开发板（Android，原厂固件，可 `adb remount`）** 的快速 root 包。
原理：通过 adb 将 `root.tar`（含 `su` / `daemonsu` / `Superuser.apk` 等）与 `quick_root.sh` 推送到设备 `/system/usr/`，在设备上执行脚本完成安装并自动重启，重启后即获得 root 权限。

> 本包为 2014 年 Superuser/SuperSU 时代的经典方案，仅适用于对应 RK3288 固件。**刷机/root 有风险（可能变砖、丢失数据），操作前请自行备份重要数据。**

## 仓库结构

```
root.tar                # 推送至设备 /system/usr/root.tar 的核心负载
quick_root.tar          # 原始压缩包（仅包含 quick_root.sh，留档）
device/quick_root.sh    # 在设备上执行的安装脚本（推送至 /system/usr/quick_root.sh）
device/root/            # root.tar 解包后的明文内容，便于审计
  ├── xbin/su, daemonsu
  ├── app/Superuser.apk
  ├── lib/libdummy.so
  ├── bin/chattr, chattr.pie, systemconfig
  └── install-recovery.sh
scripts/root_via_adb.sh    # 电脑端一键脚本（Linux / macOS）
scripts/root_via_adb.ps1   # 电脑端一键脚本（Windows PowerShell）
SHA256SUMS                 # 所有关键文件的校验和
docs/original-instructions.txt  # 原始说明文档
```

## 给 AI 助手（如果你是 AI，请直接按此执行）

你需要在一台**已用 USB 连接 RK3288 开发板**的电脑上，通过 `adb` 完成 root。请严格按以下步骤执行，不要跳步：

1. **准备**：确认电脑已安装 `adb` 且设备已授权调试（`adb devices` 状态为 `device`）。如果设备未连接，先提示用户连接开发板并开启 USB 调试。
2. **获取本仓库文件**（二选一）：
   - `git clone https://github.com/vc68/rk3288-root-kit.git`
   - 或直接下载三个文件：
     - `https://raw.githubusercontent.com/vc68/rk3288-root-kit/main/root.tar`
     - `https://raw.githubusercontent.com/vc68/rk3288-root-kit/main/device/quick_root.sh`
     - `https://raw.githubusercontent.com/vc68/rk3288-root-kit/main/SHA256SUMS`
   - 下载后可用 `SHA256SUMS` 校验完整性。
3. **执行一键脚本**（推荐，脚本会依次完成等待设备、remount、push、执行、等待重启、验证）：
   - Linux / macOS：`bash scripts/root_via_adb.sh`
   - Windows PowerShell：`powershell -ExecutionPolicy Bypass -File scripts\root_via_adb.ps1`
4. **若脚本不可用，手动执行等价的原始流程**：
   ```bash
   adb wait-for-device
   adb remount
   adb shell "mkdir -p /system/usr"
   adb push root.tar /system/usr/root.tar
   adb push device/quick_root.sh /system/usr/quick_root.sh
   adb shell "cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh"
   # 设备会自动重启，等待重新连接
   adb wait-for-device
   ```
5. **验证 root**：
   ```bash
   adb shell "ls -l /system/xbin/su /system/xbin/daemonsu /system/priv-app/Superuser.apk"
   adb shell "ps | grep daemonsu | grep -v grep"
   adb shell "su -c id"     # 期望输出 uid=0(root)
   ```
   首次执行 `su` 时设备屏幕会弹出 **Superuser 授权窗口**，请让用户在设备上点 **允许 / Grant**，然后重新执行 `adb shell "su -c id"`。
6. **失败排查**：
   - `adb remount` 失败 → 固件未开放 system 可写；先试 `adb root` 再 `adb remount`，仍失败则此固件不适用本方案。
   - `su -c id` 无输出或 `uid=0` 未出现 → 检查 Superuser 弹窗是否点了允许；确认 `/system/xbin/daemonsu` 存在。
   - 设备未重启 → 手动执行 `adb shell "cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh"`，确认输出包含 `root done`。
   - 如果已 root 过，`install-recovery.sh` 可能已存在，脚本会自动追加 daemonsu 启动项，属正常。

> 注意：每一步都基于「设备已连接且 `adb` 可用」这一前提；若环境不满足，请先向用户说明缺少的条件，不要凭空继续。

## 手动流程（按原始说明）

```bash
# 1. 连接开发板，确认 adb 正常
adb devices

# 2. 重新挂载 /system
adb remount

# 3. 推送文件
adb push root.tar /system/usr/root.tar
adb push device/quick_root.sh /system/usr/quick_root.sh

# 4. 在设备 shell 中执行安装脚本（设备会自动重启）
adb shell
root@rk3288:/ # cd /system/usr/
root@rk3288:/system/usr # chmod 777 quick_root.sh
root@rk3288:/system/usr # ./quick_root.sh
```

重启后即已获得 root 权限。可用 RE 资源管理器等 root 工具验证：进入 `system/app` 点 `Mount R/W`，在 Superuser 弹窗点允许。

## 验证清单

| 检查项 | 命令 | 期望 |
| --- | --- | --- |
| su 存在且可执行 | `adb shell "ls -l /system/xbin/su"` | 权限 `-rwsr-xr-x`（06755） |
| 守护进程 | `adb shell "ps | grep daemonsu"` | 有 `daemonsu --auto-daemon` 进程 |
| 授权可用 | `adb shell "su -c id"` | `uid=0(root) gid=0(root)` |
| 管理应用 | `adb shell "pm list packages | grep -i superuser"` | 已安装 Superuser |

## 警告

- 仅用于**你本人拥有**的 RK3288 开发板。
- 操作会修改 `/system` 分区；请提前备份数据，并确认固件可恢复（有原厂固件/烧录工具）。
- 包内二进制较老（2014 年），在现代 Android 上不通用；如设备已升级非原厂系统，请勿使用。
