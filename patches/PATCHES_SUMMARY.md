# Technical Patch Summary (v1 → v5)

All modifications live inside `system_a` (with vendor debloat only in the SP Flash `super.img`). `boot_a` (stock Linux `4.19.127`), `preloader`, `nvram`, `nvdata`, and `userdata` are untouched.

## 1. Wi-Fi & IPv4 Internet Fix on Legacy `4.19.127` Kernels (3 Layers)

### Layer 1 (`v1`) — Network Defaults (`scripts/phh-on-boot.sh`)
- Every boot on kernels `4.19.*|4.14.*|4.9.*|4.4.*`:
  - `settings put global restricted_networking_mode 0`
  - `setprop persist.sys.phh.traffic_indicator_fallback true`
- One-time (`persist.sys.uzair.init_done=1`):
  - `private_dns_mode=off`, `captive_portal_detection_enabled=0`, `captive_portal_mode=0`
  - `ntp_server=2.android.pool.ntp.org`
  - `wifi_sleep_policy=2`, `wifi_scan_always_enabled=0`, `ble_scan_always_enabled=0`

### Layer 2 (`v2/v4`) — 1-byte `clatd` Patch (`/system/phh/libservice-connectivity.so`)
- **Problem:** Android 17 `ClatCoordinator` passes `POSIX_SPAWN_CLOEXEC_DEFAULT` (`0x100`) to `posix_spawn()`. Bionic calls `close_range(3, ~0U, CLOSE_RANGE_CLOEXEC)`, which returns `ENOSYS` on `4.19.127` and exits `127` (`status=32512`) before executing `clatd` — breaking IPv4 over IPv6-only Wi-Fi hotspots (e.g., Jio 464XLAT).
- **Fix:** Single-byte patch at offset `0xd709` (`0x28 -> 0x08`) clearing `POSIX_SPAWN_CLOEXEC_DEFAULT`, bind-mounted via `scripts/phh-on-data.sh` (only on kernels `4.*|5.[0-9].*|5.10.*`) over `/apex/com.android.tethering*/lib64/libservice-connectivity.so`.

### Layer 3 (`v5`) — `BpfNetMaps` Firewall Fix (`/system/phh/service-connectivity.jar`)
- **Problem:** On `4.19.127`, `map_netd_uid_owner_map` fails/is unavailable while `map_netd_configuration_map` is open. `BpfNetMapsUtils.getUidNetworkingBlockedReasons()` (`code_off=0x60480`) did not reset `config=0` in its `catch` handler, and `BpfNetMaps.setChildChain()` still wrote `ALLOW_CHAINS` bits — blocking every app `UID >= 10000` with `blockedReasons=40` (`net::ERR_NAME_NOT_RESOLVED`) while `shell`/`curl`/`ping` (`UID < 10000`) worked.
- **Fix:** In-place bytecode patch in `classes.dex` (`v039`, `ZIP_STORED`, 4-byte aligned, recomputed DEX `SHA-1`, `Adler-32`, and LFH/CD `CRC-32`; `com.android.tethering.capex` left untouched and signed):
  1. `BpfNetMaps.getUidNetworkingBlockedReasons` (`co=0x8d434`, raw `0x8d444`, 22 B) → `return 0;`
  2. `BpfNetMaps.isUidNetworkingBlocked` (`co=0x8d1c4`, raw `0x8d1d4`, 22 B) → `return false;`
  3. `BpfNetMaps.isChainEnabled` (`co=0x8d114`, raw `0x8d124`, 14 B) → `return false;`
  4. `BpfNetMaps.getUidRule` (`co=0x8d45c`, raw `0x8d46c`, 14 B) → `return 1;` (`FIREWALL_RULE_ALLOW`)
  5. `BpfNetMaps.setChildChain` (`co=0x8fb18`, insn `0005` raw `0x8fb32`, 4 B) → `const/4 v5, 0; nop;` (branches to existing `return-void;`, preserving `TRY` blocks)
- Bind-mounted via `scripts/phh-on-data.sh` alongside `libservice-connectivity.so` (guarded to kernels `4.*|5.[0-9].*|5.10.*`).
- **Live-verified on phone:** `blockedReasons=` dump is empty (down from 9 apps blocked with `40`), `BpfNetMapsUtils` logcat errors are gone, `Jelly` loads `https://www.google.com/` over Jio IPv6-only hotspot (`v4-wlan0` RUNNING, `IS_VALIDATED`).

## 2. Smoothness, Memory, I/O & Hardware Tweaks (`v3` → `v5`)
- **From `3Rr0rExE404/treble_patches` & AxionAOSP:**
  - `persist.sys.activity_anim_perf_override=true` (cached 133 ms programmatic activity transitions)
  - `persist.sys.phh.sf_disable_backpressure=1` (prevents MT6765 HWC present-fence livelock)
  - `persist.sys.phh.sf_auto_latch_unsignaled=1`
- **From `cawilliamson/treble_restlessos` (3 GB RAM rule):**
  - `max_cached_processes=24`, `use_freezer=true`, `cached_apps_freezer=enabled`
- **From `7829hw/android_device_xiaomi_cereus` (`lineage-24.0`, MT6762/4.19):**
  - 60 Hz VSync phase offsets (`8300000` / `830000` / `0`), triple buffering (`max_frame_buffer_acquired_buffers=3`)
  - `media.stagefright.thumbnail.prefer_hw_codecs=true`
  - `sched_pelt_multiplier=2`, guarded `uclamp` caps (`top-app`/`camera-daemon` `latency_sensitive=1`, `system-background max=40`, `background max=50`)
  - Background AOT compilation (`settings`, `launcher3`, `systemui`)
- **From `aknowna/android-dev-lab` (4.19 / PowerVR GE8320 / LOS 24.0):**
  - `ro.phh.bt_workaround.default=mediatek`, `persist.sys.bt.unsupported.commands=182`
- **LMKD tuned for LAVA Z3 UP 2 stock vendor + 3 GB RAM:**
  - `ro.lmk.use_psi=true`, `psi_partial_stall_ms=70`, `psi_complete_stall_ms=70`, `thrashing_limit=30`, `thrashing_limit_decay=50`, `downgrade_pressure=60`, `swap_free_low_percentage=20`, `kill_heaviest_task=true`, `kill_timeout_ms=200`
  - Safe heap floor kept (`256m` / `512m`)
- **From `AquaticAzelf/oppo-a5s-gsi-repack` (MT6765 3 GB eMMC, applied after `sleep 10`):**
  - `mmcblk0`/`mmcblk1`: `deadline` scheduler, `read_ahead_kb=128`, `nr_requests=128`, `iostats=0`, `rq_affinity=1`, `rotational=0` (`dm-*` `read_ahead_kb=128`)
  - VM: `dirty_ratio=10`, `dirty_background_ratio=5`, `dirty_expire_centisecs=1000`, `dirty_writeback_centisecs=200`, `swappiness=100`, `page-cluster=0`, `watermark_scale_factor=125`, `min_free_kbytes=16384`
  - `schedtune`: `top-app` `boost=5`, `prefer_idle=1`; `foreground`/`background` `boost=0`
  - CFS: `sched_tunable_scaling=0`, `latency=10ms`, `min_gran=1.5ms`, `wakeup_gran=1ms`, `sched_child_runs_first=1`
- **Debloat & Overhead Trim:**
  - Profiling daemons disabled (`profcollectd=false`, `heapprofd=0`, `traced_perf=0`, `traced=0`, `iorapd=false`, `minidebuginfo=false`)
  - `adservices.api`, `ondevicepersonalization.services`, `federatedcompute.services` disabled via `pm disable-user`
  - Background blur OFF (`ro.surface_flinger.supports_background_blur=0`)
  - VNDK trimmed to `v30` only, 437 unused OEM overlays removed, 17 bloat apps removed (+ `Moj.apk` removed from vendor in SP Flash `super.img`)
