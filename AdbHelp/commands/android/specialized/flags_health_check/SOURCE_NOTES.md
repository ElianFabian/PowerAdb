# flags_health_check

**Source-derived reference.** Based on the AOSP Android 10 and Android 13 implementations and the current source. Availability and behavior on individual emulator builds have yet to be verified.

The executable takes one operand that selects a recovery mode.

| Mode | Behavior in the reviewed implementation |
| --- | --- |
| `BOOT_FAILURE` | Checks the stored failed-boot counter. Below four, it increments the counter and returns. When the stored counter is already four or more, it proceeds with the reset. |
| `UPDATABLE_CRASHING` | Proceeds with the reset without checking the boot counter. |

The parser has no help switch. The Android 13 and current versions also check whether rescue-party handling is disabled before processing the mode. Reset modes can change device configuration and stay outside automated help probes.

[Android 10 entry point](https://android.googlesource.com/platform/system/server_configurable_flags/+/refs/tags/android-10.0.0_r1/disaster_recovery/disaster_recovery.cc) · [Android 13 entry point](https://android.googlesource.com/platform/system/server_configurable_flags/+/refs/tags/android-13.0.0_r1/disaster_recovery/disaster_recovery.cc) · [Current entry point](https://android.googlesource.com/platform/system/server_configurable_flags/+/refs/heads/main/disaster_recovery/disaster_recovery.cc) · [Current reset implementation](https://android.googlesource.com/platform/system/server_configurable_flags/+/refs/heads/main/libflags/server_configurable_flags.cc#101)
