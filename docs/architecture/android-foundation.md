# Android Application Foundation

## Product boundary
NaeemSoft Network is a native-installable Android application for the network owner and authorized distributors. It is separate from the subscriber captive portal. An ordinary internet subscriber must not see the management app or its administrative screens.

## Selected application stack
- Flutter for the Android management UI.
- Kotlin for Android-specific services and platform integration.
- SQLite for local-first operational storage.
- Vendor adapters for router, access-point, and authentication integrations.

## Current foundation in this branch
- Flutter package manifest.
- Arabic-first Material application entry point with Arabic, English, and French locale declarations.
- Login screen shell.
- Customer-session screen shell with an explicit empty/unconnected state.
- Vendor-neutral device adapter contract for health, active sessions, and confirmed disconnect results.

## Not implemented yet
- Authentication backend, password hashing, account recovery, role/permission enforcement.
- SQLite schema, migrations, encryption, backup, and synchronization.
- Android native foreground monitoring service and restart recovery.
- Router/vendor integrations (RouterOS, SNMP, RADIUS/CoA, and other vendor APIs).
- Device discovery, topology mapping, alert delivery, voucher lifecycle enforcement.
- Captive portal and PPPoE integration.
- APK build and device testing.

## Security and correctness requirements
1. UI visibility is not authorization. Enforce every action in the service/data layer.
2. Router or authoritative authentication service is the source of truth for live sessions.
3. Disconnect must be reported successful only after device-side confirmation.
4. Unsupported values must be shown as unavailable, never guessed.
5. When polling fails, mark data stale and show the last successful update time.
6. Store device credentials securely; never include secrets in logs or source control.
7. Local authentication and enforcement must continue without optional cloud connectivity.

## Next implementation sequence
1. Add authentication and role/permission domain model.
2. Add SQLite persistence and migrations.
3. Add router integration interface tests and first supported vendor adapter after confirming target router models and firmware.
4. Add monitoring scheduler/service and alert pipeline.
5. Implement voucher expiry enforcement at the network authentication layer.
6. Add integration tests with actual router hardware and build/sign the Android APK.
