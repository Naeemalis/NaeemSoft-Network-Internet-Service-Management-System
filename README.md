# NaeemSoft Network

**Internet Service Management System** — Android-first management software for independent internet service providers and wireless networks.

## Product direction
- Android management application for the network owner and authorized distributors.
- Flutter UI, Kotlin platform services, and SQLite local-first storage.
- Hotspot and PPPoE support through real router/authentication integrations.
- Multi-vendor routers and wireless devices through adapter-based integrations.
- Subscriber voucher lifecycle, distributor accounts, network monitoring, and financial reporting.
- Arabic, English, and French interface support.
- No software license activation or subscription lock.

## Current implementation status
The `feature/android-foundation` branch now includes:
- Flutter application entry point with first-run installation gate.
- First-run form for network identity and initial System Manager account.
- Local SQLite schema for users, roles, permissions, network settings, devices, and audit events.
- Atomic first-run setup transaction.
- PBKDF2-HMAC-SHA256 password hashing with per-password salt.
- Login connected to local account verification and permission loading.
- Permission-aware management home and logout audit.
- User administration for network operators and distributors, including per-user permission assignment and account activation/deactivation.
- SQLite schema version 2 migration for per-user permission grants, with audit events for account administration.
- Distributor onboarding with manager approval/rejection and suspension/reactivation.
- Voucher package definitions and per-distributor package entitlements with per-request, daily, and monthly quantity limits.
- Distributor portal for submitting voucher requests, plus manager review/approval/rejection and audit events.
- SQLite schema version 3 migration for distributor profiles, package entitlements, and voucher request records.
- SQLite schema version 4 for distributor stock movements, distributor-reported sales, and a currency-separated debit/credit account ledger.
- SQLite schema version 5 for unique voucher credentials, encrypted passwords, distributor ownership, and package snapshots.
- Voucher delivery generates a unique username and encrypted password per approved card; each card stores an immutable package snapshot.
- Manager and approved-distributor voucher inventory screens list card identities with ownership-scoped password reveal and copy-to-clipboard.
- Selected assigned vouchers can be exported to an on-demand A4 PDF sheet (up to ten cards per page) with Arabic labels and network/package names using an installed Android Noto Arabic font.
- Explicit delivery of approved requests into stock, sale stock validation, and audit events for stock/account operations.
- Manager-entered router profile screen for vendor/model/address/port/protocol and Hotspot/PPPoE mode; management credentials are stored through Android secure storage, not SQLite.
- Customer-session screen shell and vendor-neutral device adapter contract.
- Password-hashing unit tests and architecture documentation.

This remains an early development foundation, **not a verified Android build**. Vendor-specific router connection tests/adapters, automatic device discovery, Kotlin background services, router/authentication provisioning, router-driven first-authentication activation and expiry enforcement, automatic wholesale/commission settlement, cashbox posting, automatic receivables, and physical-device tests are still pending. Distributor quantity stock, individual voucher identities, reported sales, and manager-entered debit/credit account entries are implemented as local foundations, but they are not yet linked to a cashbox, router redemption events, or customer activation. Android platform/Gradle scaffold has not yet been verified, and no APK is available.

## Documentation
- [User accounts and permissions](docs/architecture/user-accounts-and-permissions.md)
- [Distributor lifecycle and voucher requests](docs/architecture/distributor-lifecycle.md)
- [Voucher engine and credential handling](docs/architecture/voucher-engine.md)
- [Voucher card printing](docs/architecture/voucher-printing.md)
- [Android foundation and implementation sequence](docs/architecture/android-foundation.md)
- [Network device onboarding and discovery](docs/architecture/network-device-onboarding.md)
- [Router profile configuration](docs/architecture/router-profile-configuration.md)
- [Customer session management requirements](docs/requirements/customer-session-management.md)

## Development checks
Once the Android platform scaffold and Flutter SDK are available, run:
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

Never connect to a router or disconnect a subscriber until the adapter is configured with explicit credentials, supported device capabilities, and tested authorization rules.
