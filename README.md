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

## Repository status
The `feature/android-foundation` branch contains the initial Flutter source foundation:
- Application entry point and Arabic-first login screen shell.
- Customer-session screen shell.
- Vendor-neutral network-device adapter contract.
- Architecture and implementation notes.

This is an early source scaffold, **not yet a complete or build-verified Android project**. Android Gradle platform files, authentication, SQLite persistence, native Kotlin services, router integrations, and automated tests remain to be implemented. No APK is available yet.

## Documentation
- [Android foundation and implementation sequence](docs/architecture/android-foundation.md)
- [Customer session management requirements](docs/requirements/customer-session-management.md)

## Development
After the Android platform scaffold and Flutter SDK setup are added, run:
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Never connect to a router or disconnect a subscriber until the adapter is configured with explicit credentials, supported device capabilities, and tested authorization rules.
