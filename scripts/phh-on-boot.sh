#!/system/bin/sh

# Disable restricted networking mode on devices without working BPF.
# Android 14+ uses BPF firewall chains to enforce restricted_networking_mode.
# On older kernels where BPF maps failed to load, the restricted chain cannot
# maintain its allowlist, causing all apps to lose network connectivity.
# The uid_owner_map is the BPF map backing firewall chain rules -- if it does
# not exist, the restricted chain cannot function and must be disabled.
# [UZAIR-LAVA-Z3-UP-2] Always disable restricted_networking_mode on legacy 4.19
# kernels (stock 4.19.127 has partial BPF, so map_netd_uid_owner_map may exist
# even when 5.10+ firewall programs fail to load).
krel="$(uname -r)"
case "$krel" in
    4.19.*|4.14.*|4.9.*|4.4.*)
        settings put global restricted_networking_mode 0
        setprop persist.sys.phh.traffic_indicator_fallback true
        log -t phh-on-boot "UZAIR: Disabled restricted_networking_mode on legacy kernel $krel"
        ;;
    *)
        if [ ! -e /sys/fs/bpf/netd_shared/map_netd_uid_owner_map ]; then
            settings put global restricted_networking_mode 0
            log -t phh-on-boot "Disabled restricted_networking_mode (BPF uid_owner_map absent)"
        fi
        ;;
esac

# [UZAIR-LAVA-Z3-UP-2] One-time safe network + snappy UI defaults (user can override later)
if [ "$(getprop persist.sys.uzair.init_done)" != "1" ]; then
    settings put global private_dns_mode off
    settings put global captive_portal_detection_enabled 0
    settings put global captive_portal_mode 0
    settings put global ntp_server 2.android.pool.ntp.org
    settings put global window_animation_scale 0.5
    settings put global transition_animation_scale 0.5
    settings put global animator_duration_scale 0.5
    settings put global wifi_sleep_policy 2
    settings put global wifi_scan_always_enabled 0
    settings put global ble_scan_always_enabled 0
    settings put system screen_off_timeout 60000
    setprop persist.sys.uzair.init_done 1
    log -t phh-on-boot "UZAIR: Applied one-time network & performance defaults"
fi

# [UZAIR-LAVA-Z3-UP-2 v3] One-time flagship-smooth animation & background trim (runs on no-wipe upgrades too)
if [ "$(getprop persist.sys.uzair.v3_smooth_done)" != "1" ]; then
    setprop persist.sys.activity_anim_perf_override true
    settings put global window_animation_scale 0.75
    settings put global transition_animation_scale 1.0
    settings put global animator_duration_scale 0.75
    settings put global cached_apps_freezer enabled
    for _pkg in com.android.adservices.api com.android.ondevicepersonalization.services com.android.federatedcompute.services; do
        pm list packages "$_pkg" 2>/dev/null | grep -qx "package:$_pkg" && pm disable-user --user 0 "$_pkg" >/dev/null 2>&1 || true
    done
    # Pre-compile hot UI apps once in background (Settings, Launcher3, WebView, browser) to eliminate first-open JIT jank
    (
        sleep 15
        for _pkg in com.android.settings com.android.launcher3; do
            pm path "$_pkg" >/dev/null 2>&1 && cmd package compile -m speed "$_pkg" >/dev/null 2>&1 || true
        done
        for _pkg in com.android.webview org.lineageos.jelly; do
            pm path "$_pkg" >/dev/null 2>&1 && cmd package compile -m speed-profile "$_pkg" >/dev/null 2>&1 || true
        done
        log -t phh-on-boot "UZAIR v3: Background speed-profile compile finished"
    ) &
    setprop persist.sys.uzair.v3_smooth_done 1
    log -t phh-on-boot "UZAIR v3: Applied flagship-smooth animation & bloat-disable defaults"
fi

# [UZAIR-LAVA-Z3-UP-2 v4 Ultimate] One-time RestlessOS/cereus/tonga defaults (works on no-wipe upgrades too)
if [ "$(getprop persist.sys.uzair.v4_ult_done)" != "1" ]; then
    # RestlessOS 0041 equivalent for 3GB RAM (<=3250MB): cap cached processes 32 -> 24 in ActivityManagerConstants
    device_config put activity_manager max_cached_processes 24 2>/dev/null || true
    # Android 17 CachedAppOptimizer freezer flag (falls back gracefully if 4.19 lacks cgroup freezer)
    device_config put activity_manager_native_boot use_freezer true 2>/dev/null || true
    settings put global cached_apps_freezer enabled
    # Ensure MediaTek BT cmd 182 workaround is live immediately
    setprop persist.sys.bt.unsupported.commands 182
    # cereus lineage-24.0 commit b2505b0acc: full AOT (-m speed) for Settings & Launcher3 + speed-profile for WebView/Jelly
    (
        sleep 20
        for _pkg in com.android.settings com.android.launcher3; do
            pm path "$_pkg" >/dev/null 2>&1 && cmd package compile -m speed "$_pkg" >/dev/null 2>&1 || true
        done
        for _pkg in com.android.webview org.lineageos.jelly; do
            pm path "$_pkg" >/dev/null 2>&1 && cmd package compile -m speed-profile "$_pkg" >/dev/null 2>&1 || true
        done
        log -t phh-on-boot "UZAIR v4: Full AOT Settings/Launcher3 + WebView/Jelly speed-profile compile finished"
    ) &
    setprop persist.sys.uzair.v4_ult_done 1
    log -t phh-on-boot "UZAIR v4: Applied max_cached_processes=24, use_freezer=true, BT-182, and AOT compile"
fi

# Disable FUSE BPF on devices whose kernels lack fuse-bpf support.
# Android 16 enables FUSE BPF by default, which requires kernel support for
# the fuse-bpf program type. On older kernels (< 5.4 without backport),
# fuseMedia.bpf fails to load and the FuseDaemon falls back to legacy mode
# but the legacy FUSE path may not work correctly on QPR2+. Setting
# persist.sys.fuse.bpf.override=false tells the FuseDaemon and vold to
# use the legacy FUSE path from the start, avoiding the failed BPF load
# and ensuring bind-mounts for Android/data and Android/obb are set up
# correctly by vold.
if [ ! -f /sys/fs/fuse/features/fuse_bpf ]; then
    setprop persist.sys.fuse.bpf.override false
    log -t phh-on-boot "Disabled FUSE BPF (kernel fuse_bpf feature absent)"
fi

# spoof post-boot props
# should be applied after boot complete to prevent breaking device features
# pstore-visible boot-progress marker: reaching this point means init
# processed sys.boot_completed, so zygote and system_server came up
echo "phhsec: phh-on-boot entered (boot completed)" > /dev/kmsg 2>/dev/null
if [ ! -f /metadata/securize_disable ]; then
  echo "phhsec: post-boot identity spoof start" > /dev/kmsg 2>/dev/null
  resetprop_phh ro.build.user nobody
  resetprop_phh ro.build.host android-build
  resetprop_phh ro.build.tags release-keys
  resetprop_phh ro.product.build.tags release-keys
  resetprop_phh ro.system.build.tags release-keys
  resetprop_phh ro.system_ext.build.tags release-keys
  resetprop_phh ro.vendor.build.tags release-keys
  resetprop_phh ro.boot.vbmeta.device_state locked
  resetprop_phh vendor.boot.vbmeta.device_state locked
  resetprop_phh ro.boot.verifiedbootstate green
  resetprop_phh vendor.boot.verifiedbootstate green
  resetprop_phh ro.boot.flash.locked 1
  resetprop_phh ro.boot.veritymode enforcing
  resetprop_phh ro.boot.warranty_bit 0
  resetprop_phh ro.vendor.warranty_bit 0
  resetprop_phh ro.warranty_bit 0
  resetprop_phh --delete ro.build.selinux
  resetprop_phh -n sys.oem_unlock_allowed 0
  resetprop_phh -n init.svc.flash_recovery stopped

  # update usb gadget strings so the host sees the real product name.
  # configfs is not guaranteed to be mounted during post-fs, so this runs
  # here instead of in the boot-critical securize path.
  model="$(getprop ro.product.model)"
  manufacturer="$(getprop ro.product.manufacturer)"
  gadget_strings="/config/usb_gadget/g1/strings/0x409"
  legacy_usb="/sys/class/android_usb/android0"
  if [ -d "$gadget_strings" ]; then
      [ -n "$model" ] && echo "$model" > "$gadget_strings/product"
      [ -n "$manufacturer" ] && echo "$manufacturer" > "$gadget_strings/manufacturer"
  elif [ -d "$legacy_usb" ]; then
      [ -n "$model" ] && echo "$model" > "$legacy_usb/iProduct"
      [ -n "$manufacturer" ] && echo "$manufacturer" > "$legacy_usb/iManufacturer"
  fi
  echo "phhsec: post-boot identity spoof done" > /dev/kmsg 2>/dev/null
fi

vndk="$(getprop persist.sys.vndk)"
[ -z "$vndk" ] && vndk="$(getprop ro.vndk.version |grep -oE '^[0-9]+')"

[ "$(getprop vold.decrypt)" = "trigger_restart_min_framework" ] && exit 0

# recover USB gadget if the UDC failed to bind during boot.
# on some exynos devices (e.g. samsung galaxy M33), the dwc3 OTG state
# machine starts the gadget before init has configured USB functions via
# configfs, leaving the UDC in a failed state with ENODEV.  cycling
# sys.usb.config forces the vendor USB init to tear down and rebuild
# the gadget cleanly.
#
# however, on devices with a fingerprint HAL, the USB config cycle can
# invalidate the TEE session that the fingerprint HAL depends on,
# breaking fingerprint after every boot without a USB cable.  skip the
# reset on these devices -- fingerprint is more important than
# ADB-over-USB on boot (ADB over WiFi still works).
udc_state="$(cat /config/usb_gadget/g1/UDC 2>/dev/null)"
if [ -z "$udc_state" ] || [ "$udc_state" = "none" ]; then
    fp_hal="$(getprop ro.hardware.fingerprint)"
    if [ -n "$fp_hal" ]; then
        log -t phh-on-boot "USB gadget not bound, but skipping reset: fingerprint HAL ($fp_hal) detected, reset would break TEE session"
    else
        usb_cfg="$(getprop persist.sys.usb.config)"
        if [ -n "$usb_cfg" ]; then
            log -t phh-on-boot "USB gadget not bound, retrying config: $usb_cfg"
            setprop sys.usb.config none
            sleep 1
            setprop sys.usb.config "$usb_cfg"
        fi
        # Restart fingerprint/biometrics HAL after USB gadget recovery.
        # The USB config cycle can disconnect the HAL's TEE session,
        # so restart both services to re-establish it.
        setprop ctl.restart vendor.fps_hal
        setprop ctl.restart vendor.biometrics-hal-1
    fi
fi

setprop ctl.start media.swcodec

for i in wpa p2p;do
	if [ ! -f /data/misc/wifi/${i}_supplicant.conf ];then
		cp /vendor/etc/wifi/wpa_supplicant.conf /data/misc/wifi/${i}_supplicant.conf
	fi
	chmod 0660 /data/misc/wifi/${i}_supplicant.conf
	chown wifi:system /data/misc/wifi/${i}_supplicant.conf
done

if [ -f /vendor/bin/mtkmal ];then
    if [ "$(getprop persist.mtk_ims_support)" = 1 ] || [ "$(getprop persist.mtk_epdg_support)" = 1 ];then
        setprop persist.mtk_ims_support 0
        setprop persist.mtk_epdg_support 0
        reboot
    fi
fi

if grep -qF android.hardware.boot /vendor/manifest.xml || grep -qF android.hardware.boot /vendor/etc/vintf/manifest.xml ;then
	bootctl mark-boot-successful
fi

### exclude Pixel devices
is_pixel=false
getprop ro.boot.hardware.platform | grep -qE -e '^gs(101|201|301)$' -e '^zuma' -e '^laguna' && is_pixel=true

if [ "$is_pixel" = false ]; then
    setprop ctl.restart sec-light-hal-2-0
    if find /sys/firmware -name support_fod |grep -qE .;then
      setprop ctl.restart vendor.fps_hal
    fi
    setprop ctl.stop storageproxyd
fi

# zram swap fallback. the GSI itself does not set up zram -- AOSP's init.rc only
# chowns /sys/block/zram0/{idle,writeback}, expecting the vendor to mkswap +
# swapon. on devices whose vendor doesn't configure swap, low-RAM foreground
# workloads (PDF/WebView renderers in isolated processes, which carry
# oom_score_adj ~1000) get OOM-reaped at the slightest memory pressure,
# producing blurry or failed renders (#92 and similar). running this at
# boot_completed (not during early init) means a vendor that already set up
# zram is left untouched -- the guard skips when any swap is already active.
# no-op when the kernel has no zram support (/sys/block/zram0 absent) or no
# RAM read is available. zram is compressed swap in RAM; disksize is half of
# MemTotal, lz4 when the kernel exposes it (else the zram default, usually
# lzo). once zram is active, raise swappiness so the kernel actually swaps
# cold anon pages to it (zram is fast/in-RAM, so high swappiness is a net
# win) and lower the dirty ratios so less RAM is held by dirty pages -- both
# only when the fallback activates, so devices with vendor zram (or no zram)
# keep their default vm sysctls. this runs in the phhsu_daemon domain, which
# already holds rw_file_perms on dev_type:blk_file (ram_device) and
# rwx_file_perms on sysfs_type:file (sysfs_zram) + proc_type writes +
# capability sys_admin, so no sepolicy companion is needed.
if [ -e /sys/block/zram0 ] && ! grep -qE '^/' /proc/swaps 2>/dev/null; then
    echo 1 > /sys/block/zram0/reset 2>/dev/null || true
    if grep -qw lz4 /sys/block/zram0/comp_algorithm 2>/dev/null; then
        echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
    fi
    memtotal_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null)
    if [ -n "$memtotal_kb" ]; then
        echo $((memtotal_kb * 1024 / 2)) > /sys/block/zram0/disksize 2>/dev/null || true
        mkswap /dev/block/zram0 >/dev/null 2>&1 || true
        swapon /dev/block/zram0 2>/dev/null || true
        echo 100 > /proc/sys/vm/swappiness 2>/dev/null || true
        echo 10 > /proc/sys/vm/dirty_ratio 2>/dev/null || true
        echo 5 > /proc/sys/vm/dirty_background_ratio 2>/dev/null || true
        log -t phh-on-boot "zram swap fallback active (swappiness=100, disksize ~half of RAM)"
    fi
fi

# redmi pad (yunluo): the novatek touch driver loads its firmware ~15s after
# probe, but surfaceflinger power cycles the panel well before that. the
# driver refuses the resume without firmware, then the delayed download hits
# a sleeping IC and fails, leaving touch dead until the next screen off/on,
# whose resume path reloads the firmware. do that cycle once here (#104).
if [ -e /proc/nvt_fw_version ] && getprop ro.vendor.build.fingerprint | grep -q -e /yunluo;then
    input keyevent KEYCODE_SLEEP
    sleep 1
    input keyevent KEYCODE_WAKEUP
    log -t phh-on-boot "cycled the screen to reload the novatek touch firmware"
fi

[ "$is_pixel" = false ] && sleep 10

# [UZAIR-LAVA-Z3-UP-2 v3] Every-boot MT6765 eMMC I/O, VM, schedtune & CFS tuning
# Placed AFTER sleep 10 so vendor init.mt6765.rc boot_completed writes (read_ahead=512, stune=0) do not overwrite us.
for _dev in mmcblk0 mmcblk1; do
    _q="/sys/block/$_dev/queue"
    [ -d "$_q" ] || continue
    case "$(cat "$_q/scheduler" 2>/dev/null)" in
        *deadline*) [ -w "$_q/scheduler" ] && echo deadline > "$_q/scheduler" 2>/dev/null || true ;;
    esac
    [ -w "$_q/read_ahead_kb" ] && echo 128 > "$_q/read_ahead_kb" 2>/dev/null || true
    [ -w "$_q/nr_requests" ]   && echo 128 > "$_q/nr_requests"   2>/dev/null || true
    [ -w "$_q/iostats" ]       && echo 0   > "$_q/iostats"       2>/dev/null || true
    [ -w "$_q/rq_affinity" ]   && echo 1   > "$_q/rq_affinity"   2>/dev/null || true
    [ -w "$_q/rotational" ]    && echo 0   > "$_q/rotational"    2>/dev/null || true
done
for _dm in /sys/block/dm-*/queue/read_ahead_kb; do
    [ -w "$_dm" ] && echo 128 > "$_dm" 2>/dev/null || true
done

# Avoid multi-second eMMC dirty-page flush freezes (default dirty_ratio=20 -> ~600MB on 3GB RAM)
[ -w /proc/sys/vm/dirty_ratio ]                && echo 10    > /proc/sys/vm/dirty_ratio                2>/dev/null || true
[ -w /proc/sys/vm/dirty_background_ratio ]     && echo 5     > /proc/sys/vm/dirty_background_ratio     2>/dev/null || true
[ -w /proc/sys/vm/dirty_expire_centisecs ]     && echo 1000  > /proc/sys/vm/dirty_expire_centisecs     2>/dev/null || true
[ -w /proc/sys/vm/dirty_writeback_centisecs ]  && echo 200   > /proc/sys/vm/dirty_writeback_centisecs  2>/dev/null || true
[ -w /proc/sys/vm/swappiness ]                 && echo 100   > /proc/sys/vm/swappiness                 2>/dev/null || true
[ -w /proc/sys/vm/page-cluster ]               && echo 0     > /proc/sys/vm/page-cluster               2>/dev/null || true
[ -w /proc/sys/vm/watermark_scale_factor ]     && echo 125   > /proc/sys/vm/watermark_scale_factor     2>/dev/null || true
[ -w /proc/sys/vm/min_free_kbytes ]            && echo 16384 > /proc/sys/vm/min_free_kbytes            2>/dev/null || true

# MT6765 schedtune UI responsiveness (gentle boost=5 avoids A53 thermal throttling)
[ -w /dev/stune/top-app/schedtune.boost ]       && echo 5 > /dev/stune/top-app/schedtune.boost       2>/dev/null || true
[ -w /dev/stune/top-app/schedtune.prefer_idle ] && echo 1 > /dev/stune/top-app/schedtune.prefer_idle 2>/dev/null || true
[ -w /dev/stune/foreground/schedtune.boost ]    && echo 0 > /dev/stune/foreground/schedtune.boost    2>/dev/null || true
[ -w /dev/stune/background/schedtune.boost ]    && echo 0 > /dev/stune/background/schedtune.boost    2>/dev/null || true

# CFS scheduler tuning (disable scaling first so kernel keeps exact values)
[ -w /proc/sys/kernel/sched_tunable_scaling ]      && echo 0        > /proc/sys/kernel/sched_tunable_scaling      2>/dev/null || true
[ -w /proc/sys/kernel/sched_latency_ns ]           && echo 10000000 > /proc/sys/kernel/sched_latency_ns           2>/dev/null || true
[ -w /proc/sys/kernel/sched_min_granularity_ns ]   && echo 1500000  > /proc/sys/kernel/sched_min_granularity_ns   2>/dev/null || true
[ -w /proc/sys/kernel/sched_wakeup_granularity_ns ] && echo 1000000 > /proc/sys/kernel/sched_wakeup_granularity_ns 2>/dev/null || true
[ -w /proc/sys/kernel/sched_child_runs_first ]     && echo 1        > /proc/sys/kernel/sched_child_runs_first     2>/dev/null || true
log -t phh-on-boot "UZAIR v3: Applied MT6765 deadline I/O, VM dirty/zram, schedtune & CFS tuning"

# [UZAIR-LAVA-Z3-UP-2 v4 Ultimate] cereus lineage-24.0 (MT6765 4.19) CPU ramp & uclamp caps (guarded)
# Halve PELT half-life (32ms -> 16ms) so schedplus/schedutil ramps 2x faster on touch/open
[ -w /proc/sys/kernel/sched_pelt_multiplier ]           && echo 2  > /proc/sys/kernel/sched_pelt_multiplier           2>/dev/null || true
# Cap background daemons/apps on A53 cores so UI animations stay stutter-free (skips silently if kernel lacks uclamp)
[ -w /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive ] && echo 1  > /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive 2>/dev/null || true
[ -w /dev/cpuctl/camera-daemon/cpu.uclamp.latency_sensitive ] && echo 1 > /dev/cpuctl/camera-daemon/cpu.uclamp.latency_sensitive 2>/dev/null || true
[ -w /dev/cpuctl/system-background/cpu.uclamp.max ]     && echo 40 > /dev/cpuctl/system-background/cpu.uclamp.max     2>/dev/null || true
[ -w /dev/cpuctl/background/cpu.uclamp.max ]            && echo 50 > /dev/cpuctl/background/cpu.uclamp.max            2>/dev/null || true

minijailSrc=/system/system_ext/apex/com.android.vndk.v28/lib/libminijail.so
minijailSrc64=/system/system_ext/apex/com.android.vndk.v28/lib64/libminijail.so
if [ "$vndk" = 27 ];then
    mount $minijailSrc64 /vendor/lib64/libminijail_vendor.so
    mount $minijailSrc /vendor/lib/libminijail_vendor.so
fi

if [ "$vndk" = 28 ];then
    mount $minijailSrc64 /vendor/lib64/libminijail_vendor.so
    mount $minijailSrc /vendor/lib/libminijail_vendor.so
    mount $minijailSrc64 /system/lib64/vndk-28/libminijail.so
    mount $minijailSrc /system/lib/vndk-28/libminijail.so
    mount $minijailSrc64 /vendor/lib64/libminijail.so
    mount $minijailSrc /vendor/lib/libminijail.so
fi

#Clear looping services
sleep 30
getprop | \
    grep restarting | \
    sed -nE -e 's/\[([^]]*).*/\1/g'  -e 's/init.svc.(.*)/\1/p' |
    while read -r svc ;do
        setprop ctl.stop "$svc"
    done

# unihertz jelly max: re-run camera enumeration in case the hal started
# before rw-system set the aux props; best effort, the props alone are
# usually enough (see the camera block in rw-system)
if getprop ro.vendor.build.fingerprint | grep -q -e Unihertz/;then
    killall camerahalserver cameraserver 2>/dev/null || true
fi
