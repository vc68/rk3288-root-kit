#!/system/bin/sh
# RK3288 quick root —— 静默模式（Silent root）
# 目标：su 直接授权，不弹 Superuser 授权窗口。
# 做法：只安装 su / daemonsu，Superuser.apk 仅保存为 .bak 备份、不启用。

 busybox tar xf ./root.tar -C ./

 sleep 5

 mount -o remount,rw /system

 cp ./root/xbin/daemonsu /system/xbin/daemonsu
 cp ./root/xbin/su /system/xbin/su
 chmod 06755 /system/xbin/su
 chmod 0755 /system/xbin/daemonsu

 # 静默模式：不启用 Superuser 管理界面（没有管理器时 daemonsu 直接放行 root 请求，不弹授权窗口）
 # 1) 移除任何生效中的 Superuser.apk
 rm -f /system/priv-app/Superuser.apk /system/app/Superuser.apk
 # 2) APK 仅留作 .bak 备份（Android 不会把 .bak 当作应用扫描）
 cp -f ./root/app/Superuser.apk /system/priv-app/Superuser.apk.bak
 chmod 0644 /system/priv-app/Superuser.apk.bak
 # 3) 若之前装过 Superuser 用户应用，卸载它，避免弹窗恢复
 pm uninstall eu.chainfire.supersu >/dev/null 2>&1

 cp ./root/lib/libdummy.so /system/lib/

 if [ ! -f /system/etc/install-recovery.sh ]; then
 echo "install-recovery.sh is not exist,so copy it"
 cp -f ./root/install-recovery.sh /system/etc/
 chmod 777 /system/etc/install-recovery.sh
 else
 	if grep -q "/system/xbin/daemonsu --auto-daemon &" /system/etc/install-recovery.sh
 		then
 		echo "install-recovery.sh  already run the su service"
 	else
 		echo "run the su service in install-recovery.sh"
 		sed -i '$a/system\/xbin\/daemonsu --auto-daemon &' /system/etc/install-recovery.sh
 	fi

 fi

 echo "root done (silent mode: no auth prompt), after 2s wiill reboot"
 rm -rf root
 sleep 2
 reboot


#add end
