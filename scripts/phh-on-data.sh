#!/system/bin/sh

# [UZAIR-LAVA-Z3-UP-2 v2] Fix clatd exit 127 (status=32512) on kernels < 5.11.
# Android 17 ClatCoordinator passes POSIX_SPAWN_CLOEXEC_DEFAULT (0x100) to
# posix_spawn; bionic calls close_range(3, ~0U, CLOSE_RANGE_CLOEXEC), which
# fails with ENOSYS on stock 4.19.127 and _exit(127)s before execve(clatd).
krel_uz="$(uname -r)"
case "$krel_uz" in
    4.*|5.[0-9].*|5.10.*)
        if [ -f /system/phh/libservice-connectivity.so ]; then
            for _apex_lib in /apex/com.android.tethering/lib64/libservice-connectivity.so /apex/com.android.tethering@*/lib64/libservice-connectivity.so; do
                if [ -f "$_apex_lib" ]; then
                    mount -o bind /system/phh/libservice-connectivity.so "$_apex_lib"
                    log -t phh-on-data "UZAIR: Bound clatd-fixed libservice-connectivity.so onto $_apex_lib (kernel $krel_uz)"
                fi
            done
        fi
        # [UZAIR-LAVA-Z3-UP-2 v5] Fix BpfNetMaps blockedReasons=40 on all app UIDs >= 10000
        # when map_netd_uid_owner_map is unavailable/failing on legacy 4.19 kernels.
        if [ -f /system/phh/service-connectivity.jar ]; then
            for _apex_jar in /apex/com.android.tethering/javalib/service-connectivity.jar /apex/com.android.tethering@*/javalib/service-connectivity.jar; do
                if [ -f "$_apex_jar" ]; then
                    mount -o bind /system/phh/service-connectivity.jar "$_apex_jar"
                    log -t phh-on-data "UZAIR: Bound bpf-firewall-fixed service-connectivity.jar onto $_apex_jar (kernel $krel_uz)"
                fi
            done
        fi
        ;;
esac

vndk="$(getprop persist.sys.vndk)"
[ -z "$vndk" ] && vndk="$(getprop ro.vndk.version |grep -oE '^[0-9]+')"

if getprop persist.sys.phh.no_vendor_overlay |grep -q true;then
	for part in odm vendor;do
		mount /mnt/phh/empty_dir/ /$part/overlay
	done
fi

if getprop persist.sys.phh.caf.media_profile |grep -q true;then
    setprop media.settings.xml "/vendor/etc/media_profiles_vendor.xml"
fi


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

# MediaTek audio HALs set the in-call level from the volumeIndex parameter, which the audio
# policy sends when sys.phh.mtk_voice_volume_index is set. The AIDL HAL only gets vendor
# parameters through the parameter parser service, as on stock system_ext. Treble app switch
# (persist.sys.phh.mtk_call_volume), on unless turned off; sys.phh.mtk_audio_hal tells the app
# to show it.
mtk_audio_hal=""
if [ -f /vendor/bin/hw/android.hardware.audio.service-aidl.mediatek ];then
    mtk_audio_hal=aidl
elif ls /vendor/lib*/hw/audio.primary.mediatek.so /vendor/lib*/hw/audio.primary.mt[0-9]*.so >/dev/null 2>&1;then
    mtk_audio_hal=hidl
fi
if [ -n "$mtk_audio_hal" ];then
    setprop sys.phh.mtk_audio_hal "$mtk_audio_hal"
    if [ "$(getprop persist.sys.phh.mtk_call_volume)" != false ];then
        setprop sys.phh.mtk_voice_volume_index true
        if [ "$mtk_audio_hal" = aidl ];then
            resetprop_phh ro.audio.ihaladaptervendorextension_enabled true
            setprop sys.phh.mtk_audio_parser true
        fi
    fi
fi
