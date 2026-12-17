# Router profile configuration

## Implemented
- The System Manager can enter the router/authentication server vendor, model, management address, port, management protocol, subscriber authentication mode (Hotspot, PPPoE, or both), and management username/password.
- Router metadata is stored in the existing `network_devices` and `network_settings` tables.
- Management username/password are stored outside SQLite through `flutter_secure_storage`; SQLite stores only a credential reference.
- Profile creation is audited. Secret values are not copied into audit details.
- A reusable `RouterCredentialVault` provides secure read/write/delete operations for future device adapters.

## Explicit boundary
- Saving a profile is not a connection test. The screen labels every saved router as untested.
- No vendor-specific adapter is implemented yet. The application does not send credentials to the device, change router configuration, provision Hotspot/PPPoE accounts, or disconnect sessions.
- A successful connection test must be implemented per vendor/model/firmware and must report the actual device response. Do not convert a saved profile into an online/healthy status.
- The entered Hotspot/PPPoE selection describes the subscriber authentication mode expected at that network. It does not imply that this mode has been provisioned on the router.

## Security and migration
- Credential references are local to this installation. Copying the SQLite database to another phone does not migrate the secure-storage secrets.
- Before device synchronization or phone replacement, implement an authenticated key/credential migration procedure.
- Credentials must never be written to logs, audit details, or ordinary SQLite settings.
