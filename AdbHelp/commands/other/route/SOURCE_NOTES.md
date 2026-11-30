# Legacy Toolbox route

The emulators for APIs 16–19, 21, and 22 list `route` and print `Invalid argument` when queried with `--help`. The Toolbox implementation initializes the error to `EINVAL` and only parses the `add` operation. It has no help handler or route-listing operation.

The source shows these forms:

```text
route add default dev INTERFACE
route add default gw GATEWAY dev INTERFACE
route add -net NETWORK netmask MASK gw GATEWAY
route add -net NETWORK netmask MASK dev INTERFACE
```

These forms add routes. The final form is accepted by the parser even though it is absent from the introductory comments. This note records source-derived syntax alongside the generated command pages. [Android 4.1 Toolbox source](https://android.googlesource.com/platform/system/core/+/refs/tags/android-4.1.2_r1/toolbox/route.c#46) · [Android 5.1 Toolbox source](https://android.googlesource.com/platform/system/core/+/refs/tags/android-5.1.1_r1/toolbox/route.c#46)
