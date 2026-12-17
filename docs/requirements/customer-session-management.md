# Customer Session Management

## Purpose
Define the live customer-session monitoring and control requirements for NaeemSoft Network. This module is for the network owner/system administrator and explicitly authorized distributor roles only. Ordinary internet subscribers must never see the administration interface.

## Administrator live view
The administrator can view currently authenticated subscribers with:
- Subscriber/customer display name when known.
- Voucher/card identifier (mask secrets; never display voucher passwords).
- Authentication method: Hotspot or PPPoE.
- Current access device/router and serving antenna/access point when discoverable.
- Current IP address and device MAC address when available.
- Session start time and elapsed connected time.
- Remaining package time and remaining data quota.
- Download/upload usage and current traffic rate when the router exposes them.
- Session state: online, disconnected, expired, quota-exhausted, or unknown.
- Last update time and data-source/adapter status.

## Search and filtering
Support filtering by online state, authentication method, router, antenna/access point, package, and distributor assignment. Search by subscriber name, voucher ID, username, IP, or MAC where available.

## Session actions
Authorized administrators may:
- Disconnect a currently active subscriber.
- Revoke or disable a voucher/account.
- Re-enable an eligible account when policy allows.
- Inspect session and action history.

A disconnect action must be sent to the network access device through its supported integration (for example RouterOS/API, RADIUS/CoA where configured, or a vendor-specific adapter). The application must report success only after receiving confirmation. If the device does not support remote disconnect, show that the action is unavailable; never simulate a disconnect in the app.

## Expiration and re-authentication
The network access device / authoritative authentication service must enforce voucher limits. When package time, data quota, or validity is exhausted, terminate access at the network layer. The subscriber is then shown the captive portal/login flow and may enter a new valid voucher. A new voucher starts a new session under its own package rules. A generated or distributed voucher does not start its usage timer; activation starts only on the first successful authentication, according to the package policy.

## Data correctness
- The router/authentication system is the source of truth for live connection state.
- Usage counters must identify whether they are session counters or package-lifetime counters.
- Do not infer remaining quota when the source counters are unavailable or stale.
- Display unknown/unavailable rather than inventing values.
- Synchronize timestamps and retain the source update time.
- Handle duplicate sessions and enforce each package's allowed simultaneous-device policy.
- If monitoring loses connectivity, mark data stale and do not present old values as live.

## Security and audit
- Enforce authorization in the service/API layer, not only by hiding UI controls.
- Record actor, target subscriber/session, action, timestamp, device, result, and failure reason for every administrative action.
- Use least-privilege credentials per device adapter; encrypt stored credentials and never log secrets.
- Ordinary subscribers can access only their own captive-portal/session experience, not the management application.

## Vendor integration
Use a vendor-adapter architecture. Capabilities vary by router, antenna, firmware, and configuration. Discovery may identify devices, but live subscriber/session details and disconnect operations require supported management APIs or protocols and valid credentials. Do not promise universal support for every device.

## Operational behavior
- Poll or subscribe to device status at configurable intervals with rate limits.
- Show last successful poll and adapter health.
- Detect device outages and mark affected sessions as unknown/stale rather than asserting every subscriber disconnected.
- Keep local network authentication and enforcement operational if optional cloud/remote access is unavailable.

## Acceptance criteria
1. An authorized administrator can see the active subscriber list with source timestamps.
2. Fields unsupported by a device are clearly marked unavailable.
3. A successful disconnect is confirmed by the router/authentication source.
4. A failed or unsupported disconnect is shown as failed/unavailable and is audited.
5. Expired or exhausted vouchers are blocked by the network authentication layer, not just by the Android UI.
6. Ordinary subscribers cannot access administrative screens or actions.
7. Loss of router connectivity marks monitoring data stale and never fabricates live status.
8. The feature works through adapters and does not assume a single network-device manufacturer.
