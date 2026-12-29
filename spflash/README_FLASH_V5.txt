================================================================
 UZAIR LineageOS 24.0 Lite v5 (A17) — LAVA Z3 UP 2 (Z3_UP_2)
================================================================
Base:     3Rr0rExE404/LineageOS_gsi 24.0-2026.12.21 (bvN4, Vanilla ext4)
Kernel:   Stock 4.19.127 (boot_a is NOT touched by this scatter)
Mode:     NO-WIPE upgrade from v1 / v2 / v4 Ultimate (userdata preserved)

WHAT'S FIXED IN v5 (on top of ALL v4 Ultimate tweaks):
  [FIX] App Internet / DNS blockedReasons=40 (net::ERR_NAME_NOT_RESOLVED)
        Root cause found live on v4:
        - In Android 17 ConnectivityService (BpfNetMapsUtils), when
          map_netd_uid_owner_map is unavailable/failing on 4.19 kernels
          while map_netd_configuration_map is open, getUidNetworkingBlockedReasons()
          forgot to reset config=0 in its catch handler, and setChildChain()
          still wrote ALLOW_CHAINS bits to map_netd_configuration_map.
        - Every app UID >= 10000 was marked blockedReasons=40 (Jelly, browsers,
          apps showed ERR_NAME_NOT_RESOLVED) while shell/curl/ping (< 10000) worked.
        Fix in v5:
        - Patched /system/phh/service-connectivity.jar (BpfNetMaps:
          getUidNetworkingBlockedReasons -> 0, isUidNetworkingBlocked -> false,
          isChainEnabled -> false, getUidRule -> ALLOW, setChildChain -> no-op)
        - Bind-mounted in /system/bin/phh-on-data.sh (on early-boot, only on
          kernels 4.x / 5.0-5.10), right alongside the working v2/v4 clatd fix
          (/system/phh/libservice-connectivity.so).
        - Recomputed DEX SHA-1, Adler-32, and ZIP CRC-32; com.android.tethering.capex
          left completely untouched and signed.

KEPT FROM v4 ULTIMATE:
  - v2/v4 clatd 1-byte fix (464XLAT IPv4 over IPv6-only Wi-Fi like Jio iPhone hotspot)
  - Smoothness / animations / AOT / LMKD / eMMC I/O / schedtune / uclamp tweaks
  - Debloated system + vendor (no Moj.apk), v30 VNDK only, custom AMOLED logo &
    bootanimation, dark wallpaper, restricted_networking_mode=0, private_dns=off.

HOW TO FLASH (SP FLASH TOOL — SAFE NO-WIPE):
  1. Open SP Flash Tool -> load MT6765_Android_scatter.txt from this folder.
  2. Mode MUST be: Download Only  (NEVER "Format All + Download"!).
  3. Verify ONLY these 5 boxes are ticked:
       [x] logo
       [x] vbmeta_a
       [x] vbmeta_system_a
       [x] vbmeta_vendor_a
       [x] super
     (boot_a, preloader, nvram, nvdata, userdata MUST remain UNTICKED.)
  4. Click Download and connect powered-off phone.
  5. Reboot normally (first boot after v5 takes ~30-60s). No data wipe needed
     when upgrading from v1/v2/v4! (If coming from stock/another ROM, wipe
     userdata in recovery once.)

VERIFY AFTER BOOT (PowerShell):
  adb shell "getprop ro.build.display.id; dumpsys connectivity | grep 'blockedReasons=' | head -n 10; logcat -d -s phh-on-data | grep UZAIR"
  Expected:
    - ro.build.display.id = UZAIR LineageOS 24.0 Lite v5 (A17)
    - phh-on-data shows BOTH libservice-connectivity.so AND service-connectivity.jar bound
    - blockedReasons=0 (or no blockedReasons=40 lines)
    - Jelly / apps load https://google.com and http://neverssl.com!

ROLLBACK:
  v1, v2, and v4 Ultimate remain untouched in the Drive folder.
================================================================
