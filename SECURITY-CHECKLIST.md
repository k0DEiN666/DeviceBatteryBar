# Security release checklist

- [ ] Review all source changes; no downloaded executable helpers.
- [ ] Confirm the only subprocesses are `/usr/bin/pmset -g accps`, `/usr/sbin/system_profiler SPBluetoothDataType`, and `/usr/bin/log show` with the fixed predicate and time window.
- [ ] Confirm no shell invocation and no user-controlled process arguments for any subprocess.
- [ ] Confirm no networking APIs or outbound connections.
- [ ] Confirm no packet capture or Bluetooth traffic interception.
- [ ] Confirm no root helper or elevated privileges.
- [ ] Confirm device names/IDs are not logged or transmitted.
- [ ] Run `swift test` and `swift build -c release`.
- [ ] Inspect linked libraries with `otool -L`.
- [ ] Sign with Developer ID; enable Hardened Runtime.
- [ ] Verify signature with `codesign --verify --deep --strict`.
- [ ] Verify Gatekeeper with `spctl --assess`.
- [ ] Notarize before distributing outside the local machine.
- [ ] Confirm no outbound connections with a network monitor.
- [ ] Measure idle CPU, memory, and wakeups in Activity Monitor/Instruments.
- [ ] Test with mouse connected, sleeping, disconnected, and battery-report unavailable.
- [ ] Verify displayed values match System Settings / `pmset -g accps`.
