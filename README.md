# RK3288 开发板一键 ROOT 工具包（静默 root 版）

适用于 **RK3288 开发板（Android，可 `adb remount` 的固件）** 的快速 root 包。

> **设计目标：静默 root —— `su` 直接授权、不弹任何 Superuser 授权窗口。**
> 做法：只安装 `su` / `daemonsu`，`Superuser.apk` 仅以 `.bak` 形式留作备份、**不启用管理应用**；没有管理器时 `daemonsu` 会直接放行 root 请求，因此任何 app 调用 `su` 都会立即拿到 root，没有弹窗、无需手动点允许。

原理：通过 adb 将 `root.tar`（含 `su` / `daemonsu` / `Superuser.apk` 等）与 `quick_root.sh` 推送到设备 `/system/usr/`，在设备上执行脚本完成安装并自动重启，重启后即获得免弹窗的 root 权限。

> 本包基于 2014 年 SuperSU/Superuser 经典方案（`su` 2.02，`eu.chainfire.supersu`），并针对静默模式修改了安装脚本。**刷机/root 有风险（可能变砖、丢失数据），操作前请自行备份重要数据。**

## 仓库结构

```
root.tar                # 推送至设备 /system/usr/root.tar 的核心负载
quick_root.tar          # 仅包含 quick_root.sh 的压缩包（已同步为静默版）
device/quick_root.sh    # 设备端安装脚本（静默模式：不启用 Superuser.apk）
device/root/            # root.tar 解包后的明文内容，便于审计
  ├── xbin/su, daemonsu
  ├── app/Superuser.apk        # 只会被安装为 .bak 备份，不启用
  ├── lib/libdummy.so
  ├── bin/chattr, chattr.pie, systemconfig
  └── install-recovery.sh
scripts/root_via_adb.sh    # 电脑端一键脚本（Linux / macOS）
scripts/root_via_adb.ps1   # 电脑端一键脚本（Windows PowerShell）
SHA256SUMS                 # 所有关键文件的校验和
docs/original-instructions.txt  # 原始说明文档（原始流程会启用 Superuser 弹窗，已被本仓库静默版取代）
```

## 给 AI 助手（如果你是 AI，请直接按此执行）

目标：让已连接的 RK3288 设备获得 **静默 root（`su -c id` 直接返回 uid=0，全程不出现任何授权弹窗）**。请严格按以下步骤执行：

1. **准备**：确认电脑有 `adb`，设备可见：
   - USB 连接：`adb devices` 状态为 `device`；
   - 或网络 adb：`adb connect <设备IP>:5555`（例如 `adb connect 192.168.2.109:5555`）。
   - 如果设备未连接，先提示用户连接开发板并确保 USB 调试/网络 adb 可用。
2. **获取本仓库文件**（二选一）：
   - `git clone https://github.com/vc68/rk3288-root-kit.git`
   - 或下载三个文件并用 `SHA256SUMS` 校验：
     - `https://raw.githubusercontent.com/vc68/rk3288-root-kit/main/root.tar`
     - `https://raw.githubusercontent.com/vc68/rk3288-root-kit/main/device/quick_root.sh`
     - `https://raw.githubusercontent.com/vc68/rk3288-root-kit/main/SHA256SUMS`
3. **幂等检查（先看是否已 root）**：
   ```bash
   adb shell "su -c id"        # 若直接返回 uid=0(root)，说明已 root
   ```
   已 root 时无需重刷；只需确认静默状态（第 5 步），若发现生效中的 `/system/priv-app/Superuser.apk` 或已安装 `eu.chainfire.supersu` 包，按第 5 步的处理方式停用它。
4. **执行一键脚本**（推荐，自动完成等待设备、`adb root`（如可用）、remount、push、执行、等待重启、验证）：
   - Linux / macOS：`bash scripts/root_via_adb.sh`
   - Windows PowerShell：`powershell -ExecutionPolicy Bypass -File scripts\root_via_adb.ps1`
   - 或手动执行：
     ```bash
     adb root || true            # userdebug 固件可先切 root adbd；不支持则忽略
     adb wait-for-device
     adb remount                 # 失败时先 adb root 再 remount
     adb shell "mkdir -p /system/usr"
     adb push root.tar /system/usr/root.tar
     adb push device/quick_root.sh /system/usr/quick_root.sh
     adb shell "cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh"
     # 设备会自动重启，等待重新连接
     adb wait-for-device
     ```
5. **验证静默 root（必须全部满足）**：
   ```bash
   adb shell "ls -l /system/xbin/su /system/xbin/daemonsu /system/priv-app/Superuser.apk.bak"
   adb shell "ls /system/priv-app/Superuser.apk /system/app/Superuser.apk 2>&1"   # 期望 No such file
   adb shell "pm list packages | grep -i eu.chainfire.supersu"                      # 期望无输出
   adb shell "ps | grep daemonsu | grep -v grep"                                    # 期望有 daemonsu 进程
   adb shell "su -c id"                                                             # 期望直接 uid=0，无任何弹窗
   ```
   - `/system/priv-app/Superuser.apk`（生效的管理器）**不允许存在**；
   - `eu.chainfire.supersu` 包**不允许安装**；
   - 若发现生效中的管理应用：`adb remount`（必要时先 `adb root`）→
     ```bash
     adb shell "rm -f /system/priv-app/Superuser.apk /system/app/Superuser.apk; \
       cp -f /system/priv-app/Superuser.apk.bak /system/priv-app/Superuser.apk.bak 2>/dev/null; \
       pm uninstall eu.chainfire.supersu"
     ```
     并确保 `/system/priv-app/Superuser.apk.bak` 存在（.bak 不会被系统当成应用扫描）。
6. **失败排查**：
   - `adb remount` 失败 → 先 `adb root` 再 `adb remount`；仍失败则固件未开放 system 可写，本方案不适用。
   - `su -c id` 没有返回 `uid=0` → 确认 `/system/xbin/daemonsu` 在跑、`/system/xbin/su` 权限为 `06755`；确认没有残留 Superuser 管理器在拦截请求。
   - 设备未重启 → 手动执行 `adb shell "cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh"`，确认输出包含 `root done (silent mode`。
   - 如果已 root 过，`install-recovery.sh` 可能已存在，脚本会自动追加 daemonsu 启动项，属正常。
7. **禁止事项（保持静默状态的关键）**：
   - **不要**安装或启用 `Superuser.apk`（不要 `pm install`、不要把 `.bak` 改回 `.apk`）；
   - **不要**安装任何 root 管理应用（SuperSU/Magisk 管理器等），否则 `su` 会重新变成弹窗授权；
   - 验证时必须用 `adb shell "su -c id"` 直接拿到 `uid=0`，不能依赖用户在屏幕上点“允许”。

> 注意：每一步都基于「设备已连接且 `adb` 可用」这一前提；若环境不满足，请先向用户说明缺少的条件，不要凭空继续。

## 手动流程（静默版）

```bash
# 1. 连接开发板，确认 adb 正常（USB 或网络 adb）
adb devices
# 网络设备：adb connect <IP>:5555

# 2. 切 root adbd（userdebug 固件可用；不支持则跳过）并挂载 /system
adb root || true
adb remount

# 3. 推送文件
adb shell "mkdir -p /system/usr"
adb push root.tar /system/usr/root.tar
adb push device/quick_root.sh /system/usr/quick_root.sh

# 4. 在设备上执行安装脚本（设备会自动重启）
adb shell "cd /system/usr && chmod 777 quick_root.sh && ./quick_root.sh"
adb wait-for-device
```

重启后即已获得**静默 root**：`adb shell "su -c id"` 直接输出 `uid=0(root)`，设备屏幕上不会出现任何授权窗口。

## 验证清单

| 检查项 | 命令 | 期望 |
| --- | --- | --- |
| su 存在且可执行 | `adb shell "ls -l /system/xbin/su"` | 权限 `-rwsr-sr-x`（06755） |
| 守护进程 | `adb shell "ps | grep daemonsu"` | 有 `daemonsu:master` / `daemonsu --auto-daemon` 进程 |
| 静默授权 | `adb shell "su -c id"` | 直接 `uid=0(root) gid=0(root)`，**无弹窗** |
| 管理器已停用 | `adb shell "ls /system/priv-app/Superuser.apk 2>&1"` | `No such file or directory` |
| 管理器已卸载 | `adb shell "pm list packages | grep -i eu.chainfire.supersu"` | 无输出 |
| 备份保留 | `adb shell "ls -l /system/priv-app/Superuser.apk.bak"` | 文件存在（`.bak` 不会被扫描为应用） |
| 开机自启 | `adb shell "grep daemonsu /system/etc/install-recovery.sh"` | 含 `/system/xbin/daemonsu --auto-daemon &` |

## 附：已实测设备记录

`192.168.2.109:5555`（RK3288 开发板）实测符合本方案的目标状态：

- Android 8.1.0（SDK 27），`userdebug` / test-keys，SELinux `Permissive`，内核 4.4.132；
- 固件 `RS-WH1012T-R74V2.0-10-D0.3X-B0V1-20210114`，`ro.debuggable=1`，`adb root` 可用、`adb remount` 成功；
- `/system/xbin/su`、`daemonsu` 的 sha256 与 `device/root/xbin/` 完全一致（`d85ebcc7…`），`su -v` 输出 `2.02:SUPERSU`；
- `/system/priv-app/Superuser.apk.bak` 存在（与 `device/root/app/Superuser.apk` 哈希相同），无生效的 `Superuser.apk`，`pm list packages` 中无 `eu.chainfire.supersu`；
- `daemonsu:master` 进程自开机运行，自启来自 `/system/etc/install-recovery.sh` 末尾的 `/system/xbin/daemonsu --auto-daemon &`；
- `su -c id` 直接返回 `uid=0(root)`，无任何弹窗。

## 附：如何恢复授权弹窗（可选，一般不需要）

如果想以后改回“弹窗授权”，在设备上执行：

```bash
adb root; adb remount
adb shell "cp /system/priv-app/Superuser.apk.bak /system/priv-app/Superuser.apk && chmod 0644 /system/priv-app/Superuser.apk"
adb reboot
```

重启后 Superuser 管理界面会生效，`su` 请求将重新弹窗询问。

## 警告

- 仅用于**你本人拥有**的 RK3288 开发板。
- **静默 root = 任何取得 shell 的 app 都能直接提权**，请只在受控的开发/内网环境中使用，不要在存放敏感数据或连接不可信网络的设备上启用。
- 操作会修改 `/system` 分区；请提前备份数据，并确认固件可恢复（有原厂固件/烧录工具）。
- 包内二进制较老（2014 年），在现代 Android 上不通用；如设备已升级非原厂系统，请勿使用。
