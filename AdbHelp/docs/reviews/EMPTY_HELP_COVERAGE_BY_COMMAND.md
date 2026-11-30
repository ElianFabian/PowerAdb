# Coverage of commands with empty help pages

This review lists the 89 `dumpsys` services and 17 top-level commands selected from the original empty pages. API 20 is outside project coverage. Results describe the emulator images used in this review. [Review and methodology](EMPTY_HELP_AND_CMD_BINDER_REVIEW.md)

## Dumpsys services

An unresolved API was listed and probed. The evidence did not establish a publishable result.

| Service | Help | State without help | Registered and silent | Unresolved | Not listed |
| --- | --- | --- | --- | --- | --- |
| `account` | — | 16–37.1 | — | — | — |
| `adb` | — | 29–37.1 | — | — | 16–28 |
| `adservices_manager` | — | 34–37.1 | — | — | 16–33 |
| `ambient_context` | — | 33–37.1 | — | — | 16–32 |
| `app_hibernation` | — | 31–37.1 | — | — | 16–30 |
| `appwidget` | — | 17–37.1 | — | 16 | — |
| `attestation_verification` | — | 35–37.1 | 33–34 | — | 16–32 |
| `audio` | — | 18–37.1 | — | 16–17 | — |
| `biometric` | — | 31–37.1 | 29–30 | — | 16–28 |
| `bluetooth_manager` | — | 30–37.1 | — | — | 16–29 |
| `bugreport` | — | 34–37.1 | 29–33 | — | 16–28 |
| `carrier_config` | — | 23–36, 37.0–37.1 | — | — | 16–22, 36.1 |
| `color_display` | — | 29–37.1 | — | — | 16–28 |
| `companiondevice` | — | 31–37.1 | 30 | — | 16–29 |
| `connmetrics` | — | 28–37.1 | — | 25–27 | 16–24 |
| `device_state` | — | 31–37.1 | — | — | 16–30 |
| `dreams` | — | 17–37.1 | — | — | 16 |
| `emergency_affordance` | — | 30–37.1 | — | — | 16–29 |
| `face` | — | 34–35 | — | — | 16–33, 36–37.1 |
| `fingerprint` | — | 24–37.1 | 21–23 | — | 16–19 |
| `font` | — | 31–37.1 | — | — | 16–30 |
| `game` | — | 33–37.1 | 31–32 | — | 16–30 |
| `gpu` | — | 29–37.1 | 24–28 | — | 16–23 |
| `hardware_properties` | — | 28–37.1 | 24–27 | — | 16–23 |
| `incidentcompanion` | — | 29–37.1 | — | — | 16–28 |
| `incremental` | — | 30–37.1 | — | — | 16–29 |
| `inputflinger` | — | 31–37.1 | 29–30 | — | 16–28 |
| `ipsec` | — | 28–37.1 | — | — | 16–27 |
| `isms` | — | 29–37.1 | 19, 22–28 | 16–18 | 21 |
| `isub` | — | 22–27, 34–37.1 | — | 28–33 | 16–21 |
| `lights` | — | 30–37.1 | — | — | 16–29 |
| `location` | — | 17–37.1 | — | 16 | — |
| `location_time_zone_manager` | — | 31–37.1 | — | — | 16–30 |
| `lock_settings` | — | 26–37.1 | 19–25 | 16–18 | — |
| `looper_stats` | — | 29–37.1 | — | — | 16–28 |
| `media.audio_flinger` | — | 19–22, 26–35 | — | 16–18, 23–25, 36–37.1 | — |
| `media.camera` | — | 17–37.1 | — | 16 | — |
| `media.extractor` | — | 24–37.1 | — | — | 16–23 |
| `media.metrics` | 30–37.1 | 26–29 | — | — | 16–25 |
| `media.player` | — | 16–27, 29–37.1 | — | 28 | — |
| `media.resource_manager` | — | 23–37.1 | — | — | 16–22 |
| `media.resource_observer` | — | 31–37.1 | — | — | 16–30 |
| `media_projection` | — | 21–37.1 | — | — | 16–19 |
| `media_router` | — | 19–37.1 | — | — | 16–18 |
| `media_session` | — | 21–37.1 | — | — | 16–19 |
| `midi` | — | 23–37.1 | — | — | 16–22 |
| `mount` | — | 16–37.1 | — | — | — |
| `network_management` | — | 16–37.1 | — | — | — |
| `network_score` | — | 21–37.1 | — | — | 16–19 |
| `network_stack` | — | 29–37.1 | — | — | 16–28 |
| `network_watchlist` | — | 28–37.1 | — | — | 16–27 |
| `performance_hint` | — | 31–37.0 | — | 37.1 | 16–30 |
| `permissionmgr` | 35–37.1 | 30–32 | 33–34 | — | 16–29 |
| `pinner` | — | 24–37.0 | — | 37.1 | 16–23 |
| `platform_compat` | — | 30–37.1 | — | — | 16–29 |
| `power` | — | 17–37.1 | — | 16 | — |
| `powerstats` | — | 31–37.1 | — | — | 16–30 |
| `remote_provisioning` | — | 34–37.1 | — | — | 16–33 |
| `role` | — | 29–37.1 | — | — | 16–28 |
| `rollback` | — | 30–37.1 | 29 | — | 16–28 |
| `runtime` | — | 29–37.1 | — | — | 16–28 |
| `safety_center` | — | 34–37.0 | — | 33, 37.1 | 16–32 |
| `sdk_sandbox` | — | 33–37.1 | — | — | 16–32 |
| `servicediscovery` | — | 17–37.0 | — | 16, 37.1 | — |
| `soundtrigger` | — | 34–37.1 | 24–33 | — | 16–23 |
| `soundtrigger_middleware` | — | 30–37.1 | — | — | 16–29 |
| `stats` | — | 29–37.1 | — | 28 | 16–27 |
| `statscompanion` | — | 28–37.1 | — | — | 16–27 |
| `statusbar` | — | 16–37.1 | — | — | — |
| `storaged` | — | 28–37.1 | 26–27 | — | 16–25 |
| `system_server_dumper` | — | 31–37.1 | — | — | 16–30 |
| `telecom` | — | 21–37.0 | — | 37.1 | 16–19 |
| `telephony.registry` | — | 16–37.1 | — | — | — |
| `tethering` | — | 30–37.1 | — | — | 16–29 |
| `textclassification` | — | 29–37.1 | 28 | — | 16–27 |
| `thermalservice` | — | 29–37.1 | 27–28 | — | 16–26 |
| `time_zone_detector` | — | 30–37.1 | — | — | 16–29 |
| `translation` | — | 31–37.1 | — | — | 16–30 |
| `trust` | — | 21–37.1 | — | — | 16–19 |
| `uimode` | — | 16–37.1 | — | — | — |
| `updatelock` | — | 16–37.1 | — | — | — |
| `vcn_management` | — | 31–37.1 | — | — | 16–30 |
| `vibrator_manager` | — | 31–37.1 | — | — | 16–30 |
| `virtualdevice` | — | 33–37.0 | — | 37.1 | 16–32 |
| `voiceinteraction` | — | 21–37.1 | — | — | 16–19 |
| `vpn_management` | — | 31–37.1 | — | — | 16–30 |
| `webviewupdate` | — | 26–37.1 | 21–25 | — | 16–19 |
| `wifi` | — | 16–37.1 | — | — | — |
| `wifip2p` | — | 18–25, 28–37.1 | — | 16–17 | 26–27 |

## Top-level commands

The evidence column lists gaps in the verified input used for this publication. Existing help pages remain available in the catalog.

| Command | Help | State without help | Unavailable | Missing verified evidence |
| --- | --- | --- | --- | --- |
| `date` | 23–37.1 | 16–22 | — | — |
| `df` | 24–37.1 | 16–23 | — | — |
| `dmesg` | 23–37.1 | 16–22 | — | — |
| `dumpsys` | 24–37.1 | 16–23 | — | — |
| `getenforce` | 24, 35, 37.0–37.1 | 18–22 | — | 16–17, 23, 25–34, 36–36.1 |
| `getprop` | 23–37.1 | 16–22 | — | — |
| `gzip` | 27–37.1 | 16–23 | — | 24–26 |
| `id` | 23–37.1 | 16–22 | — | — |
| `ifconfig` | 23–37.1 | 16 | — | 17–22 |
| `ls` | 24–26, 29, 33–35, 37.0–37.1 | 16–23 | — | 27–28, 30–32, 36–36.1 |
| `lsmod` | 24, 35, 37.0–37.1 | 16–22 | — | 23, 25–34, 36–36.1 |
| `lsof` | 24–27, 35, 37.0–37.1 | 16–23 | — | 28–34, 36–36.1 |
| `netstat` | 24, 35, 37.0–37.1 | 16–22 | — | 23, 25–34, 36–36.1 |
| `printenv` | 21–37.1 | 16–19 | — | — |
| `ps` | 26–28, 35, 37.0–37.1 | 16–25 | — | 29–34, 36–36.1 |
| `sleep` | 16–17, 26–37.1 | 18–23 | — | 24–25 |
| `uptime` | 24–27, 35, 37.0–37.1 | 16–23 | — | 28–34, 36–36.1 |
