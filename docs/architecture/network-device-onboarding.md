# Network Device Onboarding and Discovery

## Decision
The System Manager owns network onboarding. Ordinary operators and card distributors do not receive router credentials or network-configuration screens unless the System Manager explicitly grants a narrowly scoped permission.

The application is vendor-neutral. It does not hard-code MikroTik or another manufacturer as the only supported router.

## Workflow
1. The System Manager completes network identity and administrator setup.
2. The System Manager opens Network Devices and starts device discovery.
3. The Android local server discovers only within network interfaces and address ranges selected by the manager.
4. Results are classified when evidence allows: vendor, model, role, management address, MAC address, and possible upstream relationship.
5. The System Manager reviews and approves discovered devices.
6. The manager supplies or selects the required management/authentication method. Secrets must be held in Android Keystore-backed secure storage, not plaintext SQLite, logs, exports, or source control.
7. The system builds a multi-hop topology: Internet source → main router → relay/backhaul devices → distribution APs → customer CPEs.
8. Monitoring starts only for approved devices and records last successful contact, status, and downstream impact.

## Discovery limits
Automatic discovery is not universal identification. Manufacturers expose different protocols and data. Some devices require SNMP, vendor APIs, SSH, controller access, or manual credentials. Unsupported devices must be shown as unidentified/unsupported, never guessed.

Discovery must be bounded to a manager-selected network scope, rate-limited, cancellable, and auditable. It must not scan arbitrary public address ranges.

## Authorization
- network.devices.discover: start and review discovery.
- network.devices.configure: approve devices and configure their connection.
- network.devices.view: view topology and health.
- Device secrets are available only to the integration service, never displayed after saving.
- Configuration changes, credential updates, reboot, and disconnect require permission and audit events.

## Multi-vendor adapter contract
Each adapter declares supported vendors, models, firmware ranges, capabilities, and required protocols. The UI reports capability-level support rather than claiming universal compatibility.

The System Manager can add multiple vendors to one topology. Model and firmware are captured during onboarding and used to select a compatible adapter.

## Failure behavior
- Unknown vendor/model: retain discovery evidence; do not invent a model.
- Authentication failure: show rejected credentials without retry storms.
- Unsupported protocol: show unsupported capability while preserving other monitoring.
- Unreachable device: mark stale/offline only according to configured health thresholds.
- Partial topology: retain known links and label unknown relationships.

## Security
Do not expose router administration ports to the public internet. Remote management must use an authenticated outbound tunnel/relay or another approved secure transport. Local authentication and operation must continue if optional cloud connectivity is unavailable.
