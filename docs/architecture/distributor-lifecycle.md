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
Approval alone is not delivery, sale, or cash collection. Delivery now generates unique credentials and assigns them to distributor inventory. It does not provision them on a router, activate them, print them, or collect payment. Do not recognize revenue merely because a request was approved or delivered.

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

## Distributor stock, sales, and account ledger (schema v4)

- An approved voucher request is not stock. The manager must explicitly deliver it; delivery writes one immutable stock movement per approved package quantity and marks the request `fulfilled` in the same SQLite transaction. A second delivery attempt is rejected.
- Distributor stock is calculated from movements: delivery/return-in/adjustment-in add units; sale/return-out/adjustment-out subtract units. Sales are rejected when the available package stock is insufficient.
- Distributors can record their reported retail sales with quantity, unit price, currency, and timestamp. Sales consume stock and are auditable. They are not automatically treated as money collected by the network.
- The network account is a separate ledger. A debit increases the distributor's amount due; a credit reduces it. The manager records charges, payments, and adjustments with currency and optional references. Balances are calculated separately per currency.
- The wholesale-versus-commission commercial agreement has not been selected. Therefore the system does not infer a network receivable from a retail sale or from request approval/delivery. Manager-entered financial charges/payments remain explicit until settlement terms and prices are configured.
- The database upgrade to version 4 creates `distributor_stock_movements`, `distributor_sales`, and `distributor_account_entries`; existing data is retained.

## Voucher credential inventory (schema v5)

- Delivering an approved request generates one unique username/password per approved card and stores the credentials in the new `vouchers` table.
- The password is encrypted with AES-256-GCM. The installation key is stored through Android secure storage; SQLite stores only ciphertext, nonce, and authentication tag.
- Each card keeps a snapshot of its package terms so later package edits do not change previously generated cards.
- Credentials are assigned to the distributor. A quantity-based reported sale consumes the oldest assigned credentials and marks them `sold` transactionally with the sale ledger.
- Implemented credential states are `assigned` and `sold`. Neither state means router activation.

## Current boundary

Router provisioning, first-authentication activation, usage/expiry enforcement, credential reveal/printing UI, cross-device synchronization, returns authorization, and automatic cash collection reconciliation remain unimplemented. Dependency resolution, Flutter analysis, tests, migration execution, and Android build/device verification have not been run.
