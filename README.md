# UZAIR LineageOS 24.0 Lite v5 (Android 17) — LAVA Z3 UP 2

Custom-tuned, debloated, Wi-Fi/IPv4-fixed **LineageOS 24.0 Lite v5 (Android 17 QPR0)** release for **LAVA Z3 UP 2** (`Z3_UP_2` / `Z3_UP_2b` / `k62v1_64_bsp` / `MT6765` / `MT6762V/WD`, stock kernel `4.19.127`, Android 11 V01 vendor `VNDK v30`, 3 GB RAM / 32 GB eMMC, PowerVR GE8320, `720x1600` 60 Hz).

- **Base GSI:** [`3Rr0rExE404/LineageOS_gsi`](https://github.com/3Rr0rExE404/LineageOS_gsi/releases) `24.0-2026.12.21` (`bvN4`, Vanilla ext4)
- **Live-verified on device:** Boot, Display, Touch, Audio, Calls/VoLTE, Bluetooth, Wi-Fi & **IPv4 over Jio IPv6-only hotspot** (`v4-wlan0` RUNNING, `IS_VALIDATED`, zero `blockedReasons=40` errors, Jelly loads `https://www.google.com/`), 0 crashes, ~1.32 GB `MemAvailable`, 4% `/data` used.

![UZAIR Boot Animation Preview](assets/bootanimation_preview.png)

## Downloads (GitHub Release `v5`)

Two packages are published under **[Releases → v5](../../releases/tag/v5)**:

| File | Size | SHA-256 | Purpose |
|---|---:|---|---|
| `UZAIR_LineageOS_24.0_Lite_v5_arm64_bvN4-gsi.img.gz` | `1162.2 MiB` | `c40a11175919144eac48df1d0cf44f8175c8944b737cd76cd91aee9256f68fb6` | Standalone `system_a` GSI (`arm64` AB Vanilla) for **Fastboot / TWRP / OrangeFox / DSU** (any MT6765/legacy `4.19` VNDK v30 phone) |
| `UZAIR_LineageOS_24.0_Lite_v5_LAVA_Z3_UP_2_SPFlash.zip` | `1366.0 MiB` | `50878df1f0f6dd6028248ffb901479ed4f072c4d7822d73d37e64bd8e4fd56a1` | Full **safe no-wipe SP Flash Tool** package for **LAVA Z3 UP 2** (`super.img` with debloated `vendor_a`, custom `logo.bin`, `vbmeta*`, `MT6765_Android_scatter.txt`) |

> Uncompressed raw GSI (`system_a.img`): `2,550,476,800` bytes (`e2fsck -fn`: clean, 0 errors), SHA-256 `f302d58c2e89bbbd1cf485db9d8a346360667267182ba2cda242ca8dc7001587`.

## Key Fixes & Improvements

1. **Wi-Fi / App Internet Fix on `4.19.127` (3 Layers)** — Full report: [`docs/UZAIR_LineageOS_24_WiFi_Internet_Fix_Report.pdf`](docs/UZAIR_LineageOS_24_WiFi_Internet_Fix_Report.pdf)
   - `restricted_networking_mode=0`, `private_dns_mode=off`, captive portal off, NTP set.
   - 1-byte `clatd` patch in `/system/phh/libservice-connectivity.so` (drops `POSIX_SPAWN_CLOEXEC_DEFAULT` because `4.19.127` lacks `close_range()`).
   - 5-method bytecode patch in `/system/phh/service-connectivity.jar` (fixes `BpfNetMaps` `blockedReasons=40` / `ERR_NAME_NOT_RESOLVED` on all app UIDs `>= 10000` while keeping `com.android.tethering.capex` untouched and signed).
2. **Smoothness & Performance Pack (`v3` → `v5`)**
   - `activity_anim_perf_override=true` (133 ms cached transitions), `sf_disable_backpressure=1`, `sf_auto_latch_unsignaled=1`, 60 Hz VSync phase offsets, triple buffering, blur disabled.
   - LMKD PSI tuned for 3 GB RAM, `max_cached_processes=24`, `cached_apps_freezer=enabled`.
   - Every-boot MT6765 `deadline` eMMC I/O, VM dirty-page limits, `swappiness=100`, `schedtune` (`boost=5`), CFS tuning, PELT multiplier & guarded `uclamp` caps.
   - MediaTek Bluetooth fix (`persist.sys.bt.unsupported.commands=182`).
   - Profiling/telemetry daemons disabled, VNDK trimmed to `v30` only, 437 OEM overlays + 17 bloat apps removed (+ `Moj.apk` removed from `vendor_a` in SP Flash ZIP).
   - Custom AMOLED cyan/black `logo.bin`, fixed `420x352` 24 fps `bootanimation.zip`, and custom dark wallpaper.

Full technical details: [`patches/PATCHES_SUMMARY.md`](patches/PATCHES_SUMMARY.md).

## Device Compatibility

### `..._SPFlash.zip` (LAVA Z3 UP 2 **ONLY**)
- **Do NOT flash on any other device**, even another MT6765 model.
- Contains LAVA Z3 UP 2's stock `vendor_a` (debloated), `MT6765_Android_scatter.txt`, `logo.bin`, and `vbmeta*.img`. Flashing it on another phone can brick the device.

### `..._arm64_bvN4-gsi.img.gz` (Standalone `system_a` GSI)
- **Required:** `arm64` AB (system-as-root / dynamic partitions), `system` partition **≥ 2.4 GiB** (`2,550,476,800` B raw), and **Android 11 vendor (`VNDK v30` ONLY)**.
- **Will NOT boot on Android 10 (`v29`) or Android 12+ (`v31–v34`) vendors** — unused VNDK APEXes were removed to keep the image small.
- **Best match:** `MT6762` / `MT6765` / MediaTek `4.19` kernel phones with Android 11 (`VNDK 30`) vendor (the `clatd` + `BpfNetMaps` Wi-Fi fixes and smoothness pack apply directly).
- **Other SoCs (`VNDK 30`):** May boot (kernel/eMMC writes are guarded), but **437 OEM overlays were removed** and `lmkd`, `vsync`, and `60 Hz` settings are tuned specifically for LAVA Z3 UP 2 (3 GB RAM / LCD). Minor cutout, brightness, or BT quirks may occur.
- Always test on other devices via **DSU Sideloader** first before flashing.

## Quick Flash Guide

### Option A — SP Flash Tool (LAVA Z3 UP 2, Recommended)
> **WARNING:** ALWAYS use **`Download Only`**. NEVER use **`Format All + Download`**. Leave `boot_a`, `preloader`, `nvram`, `nvdata`, and `userdata` **UNTICKED**.

1. Extract `UZAIR_LineageOS_24.0_Lite_v5_LAVA_Z3_UP_2_SPFlash.zip`.
2. Open SP Flash Tool → load `MT6765_Android_scatter.txt`.
3. Mode: **`Download Only`**. Only these 5 partitions ticked: `logo`, `vbmeta_a`, `vbmeta_system_a`, `vbmeta_vendor_a`, `super`.
4. Click **Download** and plug in powered-off phone.
5. Reboot normally (no wipe needed when upgrading from `v1`/`v2`/`v4`; coming from Stock A11, wipe via `fastboot erase metadata && fastboot -w && fastboot reboot`).

### Option B — Standalone GSI (`.img.gz`)
1. Decompress `UZAIR_LineageOS_24.0_Lite_v5_arm64_bvN4-gsi.img.gz` to get the raw ext4 `system.img` (`2.38 GiB`).
2. Flash via `fastbootd` (`fastboot flash system system.img`), TWRP/OrangeFox (`Install Image → System`), or DSU Sideloader.
3. If clean flashing from another ROM, format data / wipe userdata once.

## Recommended Post-Flash Settings (Tested Live on LAVA Z3 UP 2)

### 1. Settings → System → Phh Treble Settings → Misc features
*(Note: dirty flashes can keep old `/data/property` values — double-check and toggle ON if needed, then reboot once.)*
- **Activity animation performance override** → **ON** (`persist.sys.activity_anim_perf_override=true`)
- **Disable backpressure propagation** → **ON** (`persist.sys.phh.sf_disable_backpressure=1`)
- **Disable SF GL backpressure** → **ON** (`persist.sys.phh.enable_sf_gl_backpressure=0`)
- **Disable SF HWC backpressure** → **ON** (`persist.sys.phh.enable_sf_hwc_backpressure=0`)
- **Auto latch unsigned** → **ON** (`persist.sys.phh.sf_auto_latch_unsignaled=1`)
- **Mediatek GED KPI support** → **ON** (`persist.sys.phh.mtk_ged_kpi=1`)
- **Rotation perf hint instead of touch** → **ON** (`persist.sys.phh.touch_hint=rotate`, turn OFF if scrolling feels uneven)
- **Bluetooth workarounds** → **`Mediatek`** (`persist.sys.bt.unsupported.commands=182`)
- Leave **Disable HW overlays**, **Latch unsigned buffers**, **Force software codecs**, **Disable FUSE storage layer**, and **Force allow Always-On Display** **OFF**.

### 2. Optional ADB Speed & AOT Compile Command (Windows PowerShell)
```powershell
adb shell "settings put global window_animation_scale 0.5; settings put global transition_animation_scale 0.5; settings put global animator_duration_scale 0.5; cmd package compile -m speed com.android.settings; cmd package compile -m speed com.android.launcher3; cmd package compile -m speed org.lineageos.jelly; cmd package compile -m speed com.android.webview; cmd package compile -m speed com.android.inputmethod.latin; cmd package compile -m speed com.android.dialer; cmd package compile -m speed com.android.messaging; cmd package compile -m speed org.lineageos.aperture; cmd package compile -m speed com.android.documentsui"
```

### 3. Verify After Boot
```powershell
adb shell "getprop ro.build.display.id; dumpsys connectivity | grep 'blockedReasons=' | head -n 10; getprop | grep -E 'activity_anim_perf|sf_disable_backpressure|bt\.unsupported\.commands|mtk_ged_kpi|enable_sf_'"
```

## Notes
- **Recent Apps "Clear all":** Open Recents and swipe all the way to the **left** end (built into `Launcher3`).
- **GPU note:** Stock MT6762/MT6765 A11 vendor ships no Vulkan ICD — keep OpenGL (`skiagl`), do **not** force `skiavk`.
- **Related Repos:**
  - Dual-boot TWRP 11 & OrangeFox 11: [`mohduzairnaim/android_device_lava_Z3_UP_2`](https://github.com/mohduzairnaim/android_device_lava_Z3_UP_2)
  - Experimental 4.19.325 kernel port (paused): [`mohduzairnaim/android_kernel_lava_Z3_UP_2_4.19`](https://github.com/mohduzairnaim/android_kernel_lava_Z3_UP_2_4.19)

## Credits
- [`3Rr0rExE404/LineageOS_gsi`](https://github.com/3Rr0rExE404/LineageOS_gsi) & [`treble_patches`](https://github.com/3Rr0rExE404/treble_patches)
- [TrebleDroid](https://github.com/TrebleDroid) & [phhusson](https://github.com/phhusson)
- [`cawilliamson/treble_restlessos`](https://github.com/cawilliamson/treble_restlessos)
- [`7829hw/android_device_xiaomi_cereus`](https://github.com/7829hw/android_device_xiaomi_cereus) (`lineage-24.0`)
- [`AquaticAzelf/oppo-a5s-gsi-repack`](https://github.com/AquaticAzelf/oppo-a5s-gsi-repack)
- [LineageOS](https://lineageos.org/)
