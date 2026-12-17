# User accounts and permissions

## Account types
- `system_manager`: the installation owner/administrator. This account receives the complete permission catalog during first-run setup.
- `network_operator`: a network operations account. It receives no implicit permissions; the manager assigns each permission.
- `distributor`: an independent voucher-distribution account. It receives no implicit permissions; the manager assigns each permission.

The account-creation workflow does not permit creating another `system_manager` account.

## Permission model
- `role_permissions` stores role-level grants.
- `user_permissions` stores explicit per-user grants.
- Effective permissions at sign-in are the union of role grants and explicit user grants.
- The current non-manager roles have no role-level grants, so each operator/distributor starts with only the permissions explicitly selected by the manager.
- The permission catalog is stored in SQLite and is the source used by the management screen.

## Manager safeguards
- Only an authenticated `system_manager` with `users.manage` may use the user-management repository.
- A manager cannot edit or deactivate the system-manager account through this workflow.
- A manager cannot deactivate their own active account.
- Account creation, permission changes, activation, and deactivation are written to `audit_log`.
- Passwords are stored as salted PBKDF2-HMAC-SHA256 hashes, never as plaintext.

## Database migration
Schema version 2 adds `user_permissions`. Existing version-1 installations receive this table through `onUpgrade`; existing users, roles, and audit records are retained.

## Current limitations
- The UI and local repository are implemented, but Flutter analysis, automated tests, and an Android build have not yet been run.
- The current permission catalog is foundational. Router actions, voucher operations, distributor settlement, and reporting must enforce permissions in their service/repository layers when those modules are implemented.
- User account records and credentials are local to this Android installation. Multi-device identity replication/synchronization is not implemented yet.
- Password reset/change and recovery flows are not implemented. The manager supplies the initial password directly.
