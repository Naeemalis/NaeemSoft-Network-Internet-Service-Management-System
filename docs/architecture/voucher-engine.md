# Voucher engine foundation

## Credential generation and ownership
- Schema version 5 adds a unique credential inventory.
- Delivering an approved request creates one unique username/password per approved card and records the matching distributor stock movement in the same SQLite transaction.
- Every credential stores a snapshot of package terms: data allowance, usage duration, validity, price, and currency.
- Passwords use AES-256-GCM. A random 256-bit installation key is held through Android secure storage; SQLite stores ciphertext, nonce, and authentication tag only. Username is authenticated as associated data.
- Credentials are assigned to the receiving distributor. A reported retail sale consumes the oldest assigned credentials and marks them sold in the same transaction as the sale and stock movement.
- A unique database constraint prevents duplicate usernames.

## Lifecycle boundaries
- Implemented inventory states: `assigned` and `sold`.
- Generation, delivery, and reported sale do not activate a card. First successful authentication must activate it through a configured router; router provisioning, redemption callbacks, expiry enforcement, consumption counters, and reconciliation are not implemented.
- The current distributor sales workflow is quantity-based. The manager and approved distributor can now browse their permitted voucher inventory, reveal a password after an explicit action, and copy the login pair to the clipboard. This does not prove that the credential was delivered to a customer.
- Printable card/PDF layouts and customer-level assignment remain unimplemented.
- Router integration remains adapter-based; the network manager chooses the vendor and model. Voucher generation does not hard-code a router brand.

## Security and verification
- The key is not stored in SQLite or source code. Restoring only the database onto another installation will not restore the decryption key; secure migration/recovery needs a deliberate policy.
- Dependency resolution, analyzer, tests, migration execution, and Android device verification have not yet been run. This implementation is not production-verified.
