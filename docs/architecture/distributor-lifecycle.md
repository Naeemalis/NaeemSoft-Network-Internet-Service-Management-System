# Distributor lifecycle and voucher requests

## Distributor onboarding
The manager creates a distributor profile and login credentials. The new account is inactive and its profile starts as `pending`; it cannot sign in before approval. The manager can approve or reject the application. Approval activates the login; rejection leaves it inactive. An approved distributor can later be suspended and reactivated by the manager.

This implementation creates the application from the manager interface. A public/self-service registration endpoint for a distributor using a separate phone is not yet implemented; it depends on the local server/device communication layer.

## Package definitions and entitlements
The manager creates voucher package definitions with:
- Data allowance in MB.
- Usage duration in minutes.
- Validity period in days.
- Price stored as an integer in the currency's smallest unit.
- ISO-style currency code.

The manager assigns specific packages to each approved distributor and configures a maximum quantity per request plus optional daily and monthly quantity limits. Distributors only see active packages assigned to their own approved profile.

## Voucher request workflow
1. The distributor signs in and submits quantities for one or more assigned packages.
2. The repository verifies the distributor is approved, the packages are assigned and active, and the request/daily/monthly limits are not exceeded.
3. A pending request is stored with a unique request number.
4. The manager approves or rejects the request. Approval cannot exceed requested quantities or the configured per-request entitlement, and cannot be given to a suspended/rejected distributor.
5. Each request and review is recorded in the audit log.

Pending requests reserve their requested quantities against the configured daily/monthly limits to avoid multiple simultaneous pending requests exceeding the allowance.

## Important accounting and integration boundary
Approval is not voucher generation, delivery, sale, or cash collection. The current workflow records approval only. Actual unique voucher credentials, router/authentication provisioning, printing, distributor stock ledger, wholesale/commission terms, settlement, receivables, and cashbox posting are not implemented yet. Do not recognize revenue merely because a request was approved.

## Database
Schema version 3 adds:
- `distributors`
- `voucher_packages`
- `distributor_package_limits`
- `voucher_requests`
- `voucher_request_items`

The version-1-to-version-3 migration creates the user-permission table and the distributor workflow tables, then seeds the new manager permissions. Existing account and audit records are retained.

## Verification status
The repository contains the implementation and migration, but Flutter analysis, automated tests, and Android build/device verification have not been run. The implementation is local SQLite only; cross-device synchronization and external distributor registration are still pending.
