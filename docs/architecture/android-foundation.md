# Android Application Foundation

## Product boundary
NaeemSoft Network is an Android management application for the network owner and authorized distributors. It is separate from the subscriber captive portal. Ordinary subscribers must not see management screens.

## Selected stack
- Flutter for the Android management UI.
- Kotlin for Android-specific services and platform integration.
- SQLite for local-first operational storage.
- Vendor-neutral adapters for routers, access points, and authentication integrations.

## Implemented in this branch
- Flutter package manifest with SQLite, path, and cryptography dependencies.
- Arabic-first application entry point with an installation gate.
- First-run setup screen for network name, owner, country, city, currency, and initial System Manager account.
- Atomic local setup transaction: initial manager, network identity, and audit event commit together or roll back.
- Login UI connected to local account verification and permission loading.
- PBKDF2-HMAC-SHA256 password hashing with per-password random salt.
- Permission-aware management home and logout audit event.
- SQLite tables for users, roles, permissions, role assignments, network settings, devices, and audit log.
- Initial System Manager role seeded with the current defined permission set.
- Vendor-neutral device adapter contract and manager-controlled discovery/onboarding specification.
- Unit tests for password hashing behavior.

## Not yet implemented or verified
- The setup flow currently stores network identity and currency as text; country-to-currency defaults and language selection are not yet implemented.
- User/role administration screens and permission enforcement in every backend operation are incomplete.
- Login attempt throttling, session timeout, secure session persistence, and password reset are not implemented.
- Android Keystore-backed storage for router credentials is not implemented.
- SQLite encryption, backup, synchronization, and post-release schema migration strategy are not implemented.
- Kotlin foreground monitoring service, restart recovery, real device discovery, vendor adapters, topology monitoring, alerts, captive portal, and PPPoE integration are not implemented.
- The Android platform folder/Gradle wrapper, APK build, and physical-device tests have not been verified.

## Security and correctness requirements
1. UI visibility is not authorization. Enforce every action in the service/data layer.
2. Router or authoritative authentication service is the source of truth for live sessions.
3. Report disconnect success only after device-side confirmation.
4. Unsupported values must be shown as unavailable, never guessed.
5. When polling fails, mark data stale and show the last successful update time.
6. Device secrets must be stored using Android Keystore-backed secure storage, never plaintext SQLite, logs, or source control.
7. Local authentication and enforcement must continue without optional cloud connectivity.
8. First-run setup must be one-time and atomic; never leave a partially initialized installation.

## Next implementation sequence
1. Add role/user administration and enforce permissions in domain services.
2. Add login throttling, session lifecycle, and secure local credential/session handling.
3. Add secure device credential storage and database migrations.
4. Implement manager-triggered bounded discovery and vendor capability detection.
5. Implement the first real vendor adapter after discovering actual target device models and firmware.
6. Add Android foreground monitoring, voucher enforcement, integration tests, and a verified APK.
