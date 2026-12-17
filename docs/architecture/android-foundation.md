# Android Application Foundation

## Product boundary
NaeemSoft Network is an Android management application for the network owner and authorized distributors. It is separate from the subscriber captive portal. Ordinary subscribers must not see management screens.

## Selected stack
- Flutter for the Android management UI.
- Kotlin for Android-specific services and platform integration.
- SQLite for local-first operational storage.
- Vendor-neutral adapters for routers, access points, and authentication integrations.

## Implemented foundation in this branch
- Flutter package manifest with SQLite, path, and cryptography dependencies.
- Arabic-first Material application entry point with Arabic, English, and French locale declarations.
- Login screen UI shell.
- Customer-session screen UI shell.
- Vendor-neutral device adapter contract for health, active sessions, and confirmed disconnect results.
- SQLite schema bootstrap for users, roles, permissions, role-permission assignments, network devices, and audit events.
- PBKDF2-HMAC-SHA256 password hashing helper with per-password random salt.
- Local authentication repository with first-manager bootstrap, sign-in verification, permission loading, and login/logout audit events.
- System Manager-controlled, vendor-neutral device discovery and onboarding specification.

## Important incomplete work
- The login screen is not yet wired to AuthRepository.
- First-run network setup and initial manager creation UI are not yet implemented.
- Role/permission administration UI and enforcement across every service are not complete.
- Android Keystore-backed secret storage is not implemented; router credentials must not be stored in the current SQLite schema as plaintext.
- SQLite encryption, backup, migrations beyond initial schema version, and synchronization are not implemented.
- Kotlin foreground monitoring service, restart recovery, router/vendor integrations, device discovery, topology monitoring, alerts, captive portal, and PPPoE integration are not implemented.
- APK build and physical-device testing have not been verified.

## Security and correctness requirements
1. UI visibility is not authorization. Enforce each action in the service/data layer.
2. Router or authoritative authentication service is the source of truth for live sessions.
3. Report disconnect success only after device-side confirmation.
4. Unsupported values must be shown as unavailable, never guessed.
5. When polling fails, mark data stale and show the last successful update time.
6. Device secrets must be stored using Android Keystore-backed secure storage, never in plaintext SQLite, logs, or source control.
7. Local authentication and enforcement must continue without optional cloud connectivity.

## Next implementation sequence
1. Build first-run setup and connect the login UI to the local authentication repository.
2. Add tests for password hashing, first-manager bootstrap, sign-in, and permission resolution.
3. Add encrypted/secure device credential storage and database migrations.
4. Implement manager-triggered bounded discovery and vendor capability detection.
5. Implement the first real vendor adapter after discovery captures actual target device models and firmware.
6. Add Android foreground monitoring, voucher enforcement, integration tests, and a verified signed APK.
