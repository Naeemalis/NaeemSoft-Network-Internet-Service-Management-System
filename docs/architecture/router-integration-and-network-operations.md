# Router integration and network operations contract

## Purpose

This contract connects the voucher engine to real router/authentication devices.
It is deliberately vendor-neutral: a router profile entered by the system
manager is configuration data, not proof that a driver exists or that the
device is reachable.

## Driver identity

A concrete driver must be selected using all of:
- manufacturer/vendor;
- exact model;
- firmware/version;
- management protocol and enabled API features.

A vendor name alone is not enough to claim compatibility. Each driver must
declare the capabilities it actually supports through
`RouterCapabilities`. Unsupported operations must fail explicitly.

## Voucher provisioning lifecycle

1. The voucher engine creates a unique username/password and immutable package
   snapshot.
2. The manager selects a configured router/authentication server.
3. The integration layer checks reachability and reads capabilities.
4. The driver provisions the credential using the package limits:
   data bytes, usage seconds and absolute validity deadline.
5. The voucher is marked provisioned only after the device confirms creation
   and returns its router-side identity.
6. First successful customer authentication is the activation event. Card
   generation, printing, distributor delivery or retail sale must not start
   customer usage time.
7. Usage is reconciled from authoritative router counters. Local cached values
   must carry their observation timestamp.
8. On exhaustion or expiry, the driver disables the credential and the system
   records completion only after device confirmation.

## Customer authentication modes

The product supports Hotspot and PPPoE. A router driver may support one or both.
The UI must not offer an unsupported mode as operational on that device.
Customer-facing screens remain limited to sign-in/session status; management
functions remain restricted to authorized staff.

## Network topology and monitoring

The network model is multi-hop:

Internet source -> main router -> backhaul/relay links -> distribution APs
-> customer CPE devices.

Every discovered or configured device should be linked through
`parent_stable_key` and carry vendor, model, role/type, management address,
last-seen timestamp and a truthful status. Monitoring should identify
downstream devices and customer sessions affected by an upstream outage.
Unknown or stale readings must not be rendered as healthy.

## Security and reliability

- Never expose router management ports directly to the public internet.
- Prefer outbound authenticated tunnels for remote administration, especially
  where carrier-grade NAT prevents inbound connections.
- Store credentials in Android secure storage, not SQLite or audit records.
- Use least-privilege router accounts and TLS where supported.
- Treat timeouts as unknown/unconfirmed, not success.
- Keep the local network operational if optional remote services are offline.
- Never log voucher passwords or router secrets.

## Current implementation boundary

The app currently has voucher identity generation, encrypted password storage,
package snapshots, distributor delivery/sales ledgers, PDF printing, router
profile storage and a basic network-device adapter contract.

This commit adds the router voucher adapter contract and capability model only.
It does **not** add a concrete vendor driver, network scan, router API call,
Hotspot/PPPoE provisioning, first-login activation callback, usage polling,
automatic disconnect, remote tunnel, or live topology monitor. Those require
testing against exact hardware and firmware. No device is advertised as
supported until its driver passes integration tests.
