# Coverage of other shell commands

This audit covers top-level versioned pages in `commands/other/`. It matches pages and reusable observations against the typed `/system/bin` and `/system/xbin` inventories for the same images. A missing inventory entry means that neither listed directory supplied a binary or symlink. A shell builtin can still be available.

The first pass found 1,089 listed command/API combinations without a page. The first publication filled 171. The full retest examined the remaining 918 combinations and filled 912, leaving six legacy `route` cases.

The direct retest recovered help for all 130 listed combinations of `tty`, `uname`, `uniq`, `wc`, `which`, `xargs`, `xxd`, and `zcat`. The three commands from the original report had only been sampled in the earlier publication. The installed images list `which` and `xargs` from API 23 and `xxd` from API 24. Their published help now covers every listed API.

The publication also filled gaps using previously captured help and confirmed empty results. For example, `id` now covers APIs 23–28. Android 6 and Android 7 both obtain the SELinux context for `id -Z`, even though the wording changes. [Android 6 Toybox source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-6.0.1_r1/toys/posix/id.c) · [Android 7 Toybox source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-7.0.0_r1/toys/posix/id.c)

Coverage includes confirmed empty pages. The `Without a reusable observation` column shows gaps in the published help range. Toybox applet pages document the dispatcher invocation and are outside this top-level table.

## Full retest

The exporter queried all 918 remaining combinations on the 23 installed API levels. It recovered 902 help observations and confirmed ten functioning cases without help through read-only runtime controls. The ten empty observations cover `ifconfig` on APIs 17–22, `gzip` on APIs 24–26, and `sleep` on APIs 24–25. API 20 is outside project coverage.

Toolbox `du` on APIs 17–18 places an unsupported-option diagnostic and its usage on the same line. Normalization splits the line and keeps the usage. Toolbox `cmp` on APIs 19 and 22 prints usage when called without operands. On APIs 27 and 34 the standalone `sed --help` response was incomplete. The exporter requested full applet help after verifying that the active executable resolves to Toybox. [Toolbox cmp source](https://android.googlesource.com/platform/system/core/+/4ae741bb34b9fe397986663e108a5091ea9ee29e/toolbox/cmp.c)

The six remaining gaps are `route` on APIs 16–19, 21 and 22. The binaries were listed and returned `Invalid argument` to the help probe. The reviewed Toolbox source validates route-add forms and reports errors. It has no help handler or read-only route query. These captures are execution failures and remain outside the processed no-help ranges. The source-derived invocation forms are recorded in [Legacy Toolbox route](../../commands/other/route/SOURCE_NOTES.md). [Android 4.1 Toolbox route](https://android.googlesource.com/platform/system/core/+/refs/tags/android-4.1.2_r1/toolbox/route.c) · [Android 5.1 Toolbox route](https://android.googlesource.com/platform/system/core/+/refs/tags/android-5.1.1_r1/toolbox/route.c)

## Semantic review

All 216 comparisons from the retest were reviewed against the captured help or the matching AOSP source. The offline processor produced 321 groups with zero pending comparisons. Two independent output directories produced identical group manifests.

Publication wrote 43 pages and retired 101 paths after grouping equivalent help. It kept 15 existing pages across 10 commands because the proposed replacement did not verify every API or match an existing capture. The coverage audit still finds exactly six gaps, all in legacy `route`.

For example, Android 14 and 15 both accept hexadecimal sorting with `sort -x`, but Android 15 adds negative sort-key positions. Android 12 swaps the filesystem block sizes reported by `stat -f` for `%s` and `%S`. The exact comparison decisions and their evidence are stored in [AdbHelpReviewEvidence.json](../../references/AdbHelpReviewEvidence.json).

| Command | Listed APIs | Published help | Published empty | Cached help without a page | Cached no-help or unavailable | Without a reusable observation | Page outside the inventory |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `acpi` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `base64` | 24–37.1 | 24–37.1 | — | — | — | — | — |
| `basename` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `bunzip2` | 26–37.0 | 26–37.0 | — | — | — | — | — |
| `bzcat` | 23–37.0 | 23–37.0 | — | — | — | — | — |
| `bzip2` | 26–37.1 | 26–37.1 | — | — | — | — | — |
| `cal` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `cat` | 16–37.1 | 16–37.1 | — | — | — | — | — |
| `cksum` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `cmp` | 16–37.1 | 16–37.1 | — | — | — | — | — |
| `comm` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `cpio` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `cut` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `date` | 16–37.1 | 23–37.1 | 16–22 | — | — | — | — |
| `dd` | 16–37.1 | 16–37.1 | — | — | — | — | — |
| `df` | 16–37.1 | 24–37.1 | 16–23 | — | — | — | — |
| `diff` | 27–37.1 | 27–37.1 | — | — | — | — | — |
| `dirname` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `dmesg` | 16–37.1 | 23–37.1 | 16–22 | — | — | — | — |
| `dos2unix` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `du` | 17–37.1 | 17–37.1 | — | — | — | — | — |
| `egrep` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `env` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `expand` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `expr` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `fallocate` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `fgrep` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `find` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `flock` | 24–37.1 | 24–37.1 | — | — | — | — | — |
| `fmt` | 28–37.1 | 28–37.1 | — | — | — | — | — |
| `free` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `getenforce` | 18–37.1 | 23–37.1 | 18–22 | — | — | — | — |
| `grep` | 17–37.1 | 17–37.1 | — | — | — | — | — |
| `groups` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `gunzip` | 27–37.1 | 27–37.1 | — | — | — | — | — |
| `gzip` | 16–37.1 | 27–37.1 | 16–26 | — | — | — | — |
| `head` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `hostname` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `hwclock` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `iconv` | 29–37.1 | 29–37.1 | — | — | — | — | — |
| `id` | 16–37.1 | 23–37.1 | 16–22 | — | — | — | — |
| `ifconfig` | 16–37.1 | 23–37.1 | 16–22 | — | — | — | — |
| `ip` | 16–17, 19–37.1 | 16–17, 19–37.1 | — | — | — | — | — |
| `logname` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `ls` | 16–37.1 | 24–37.1 | 16–23 | — | — | — | — |
| `lsmod` | 16–37.1 | 23–37.1 | 16–22 | — | — | — | — |
| `lsof` | 16–37.1 | 24–37.1 | 16–23 | — | — | — | — |
| `lspci` | 27–37.1 | 27–37.1 | — | — | — | — | — |
| `lsusb` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `md5sum` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `mktemp` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `modinfo` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `more` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `mount` | 16–37.1 | 16–37.1 | — | — | — | — | — |
| `mountpoint` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `netstat` | 16–37.1 | 23–37.1 | 16–22 | — | — | — | — |
| `nice` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `nl` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `od` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `paste` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `pgrep` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `pidof` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `pmap` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `printenv` | 16–37.1 | 21–37.1 | 16–19 | — | — | — | — |
| `printf` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `ps` | 16–37.1 | 26–37.1 | 16–25 | — | — | — | — |
| `readelf` | 30–37.1 | 30–37.1 | — | — | — | — | — |
| `readlink` | 19–37.1 | 19–37.1 | — | — | — | — | — |
| `route` | 16–25 | 23–25 | — | — | — | 16–22 | — |
| `sed` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `seq` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `setsid` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `sha1sum` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `sha224sum` | 26–37.1 | 26–37.1 | — | — | — | — | — |
| `sha256sum` | 26–37.1 | 26–37.1 | — | — | — | — | — |
| `sha384sum` | 26–37.1 | 26–37.1 | — | — | — | — | — |
| `sha512sum` | 26–37.1 | 26–37.1 | — | — | — | — | — |
| `sleep` | 16–37.1 | 16–17, 26–37.1 | 18–25 | — | — | — | — |
| `sort` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `split` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `sqlite3` | 16–34 | 16–34 | — | — | — | — | — |
| `stat` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `strings` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `sysctl` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `tac` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `tail` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `tar` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `taskset` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `tee` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `time` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `timeout` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `top` | 16–37.1 | 16–37.1 | — | — | — | — | — |
| `toybox` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `tr` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `tty` | 24–37.1 | 24–37.1 | — | — | — | — | — |
| `ulimit` | 24–37.1 | 24–37.1 | — | — | — | — | — |
| `uname` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `uniq` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `unix2dos` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `uptime` | 16–37.1 | 24–37.1 | 16–23 | — | — | — | — |
| `usleep` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `vmstat` | 16–37.1 | 16–37.1 | — | — | — | — | — |
| `wc` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `which` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `xargs` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `xxd` | 24–37.1 | 24–37.1 | — | — | — | — | — |
| `yes` | 23–37.1 | 23–37.1 | — | — | — | — | — |
| `zcat` | 27–37.1 | 27–37.1 | — | — | — | — | — |
