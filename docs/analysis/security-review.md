# Security Review

Static review of the codebase as of `main` @ `bd49310` (v0.2.0, 2026-08), updated after the 2026-08 hardening pass. This is the working document for the "security hardening" milestone: each finding has an ID, severity, and remediation sketch. When a finding is fixed, move it to the *Resolved* section with the PR reference.

Severity scale: **High** = practical account/session compromise under a realistic threat model; **Medium** = meaningful weakening of the security posture; **Low** = defense-in-depth / hardening; **Info** = document-and-accept candidates.

## Open findings

### SEC-8 · Info · No rate limiting
The gem relies entirely on Devise `lockable` (if enabled) to slow credential stuffing; `sign_in`/`sign_up`/`refresh` are otherwise unthrottled. Out of scope to implement in-gem. The README "Security recommendations" section now recommends `rack-attack` (or equivalent) on the token endpoints; keeping open as Info in case in-gem throttling hooks are ever wanted.

### SEC-9 · Info · `sign_up.extra_fields` is a mass-assignment and disclosure lever
Fields listed there are both *writable at sign-up* and *echoed in every token/info response* (`TokenResponse#default_resource_owner`). A host app adding `:role` or `:admin` here creates a privilege-escalation hole. Warnings shipped 2026-08 in the README (config example + "Security recommendations"); keeping open as Info because the sharp edge itself remains.

### SEC-10 · Info · Deliberate CSRF skip
`skip_before_action :verify_authenticity_token` is correct for bearer-token endpoints; note that accepting tokens from params (`SEC-3`, opt-in since 1.0) is what keeps CSRF relevant — cookie-less bearer auth in the header is not CSRF-able.

## Positive observations

- Default generators use `Devise.friendly_token(60)` — ample entropy, URL-safe.
- Password verification delegates to Devise (`valid_password?` is constant-time via `Devise.secure_compare` internally; lockable counters handled by `valid_for_authentication?`).
- `dependent: :destroy` on the owner association prevents orphaned live tokens after account deletion.
- Params are strictly `permit`ted from `authentication_keys` + Devise defaults + explicit config.
- Sign-up wraps user+token creation in a transaction; do-notation failure unwinds roll it back.

## Resolved

### SEC-13 · High · Self-registration on models without `:registerable` — *resolved*
Found while writing the multi-model guide (request probe): `POST /<scope>/tokens/sign_up` created accounts for any `devise :api` model, even one without Devise's `:registerable` module — e.g. an `Admin` model meant to have no sign up returned `201` and created an admin. Sign up now also requires `:registerable` (otherwise `sign_up_disabled`), matching Devise's registrations. Covered by `spec/requests/configuration_overrides_spec.rb`.

### SEC-3 · Medium · Tokens accepted in URL params by default — *resolved in 1.0*
`authorization.location` defaulted to `:both`, so `GET /users/tokens/info?access_token=…` worked and query-string tokens landed in server/proxy/CDN logs, browser history and `Referer` headers. The default is now `:header`; `:params`/`:both` remain available as an explicit opt-in. Covered by `spec/requests/authentication_spec.rb` (param ignored by default).

### SEC-1 · High · Tokens stored in plaintext — *resolved (default on)*
Tokens were stored raw, so anyone with read access to the table (backup leak, SQL injection elsewhere, SQL logs) held live bearer credentials. `api.hash_tokens` (default `true`) stores SHA-256 digests via `Devise::Api::TokenSecrets`; raw tokens are returned once at issuance and looked up by digest. Existing installs digest their rows in place with the `devise_api:upgrade` migration (sessions survive, chains stay linked). Also resolves SEC-6. Covered by `spec/devise/api/token_spec.rb` ("token hashing") and `spec/devise/api/generators/upgrade_generator_spec.rb`.

### SEC-6 · Low · Token lookup is not constant-time — *resolved by SEC-1*
Lookups now compare digests of the presented token, so response timing reveals nothing useful about stored tokens.

### SEC-11 · High · Tokens kept working for inactive (locked/unconfirmed) owners — *resolved (default on)*
Found in the 2026-12 analysis (request probe): after `lock_access!`, the owner's access token still authenticated (`200`) and `/refresh` minted new pairs; unconfirmed sign-ups received working tokens. Locking an account therefore did not end its API sessions. Fixed by `require_active_resource_owner` (default `true`): `authenticate_devise_api_token!` and `refresh` reject with `inactive_resource_owner`, and sign-up issues no token to a not-yet-active owner. Covered by `spec/requests/token_owner_state_and_scope_spec.rb`.

### SEC-12 · Medium · No scope isolation between Devise models — *resolved*
An `AdminUser` token was accepted by `GET /users/tokens/info` and refreshed by `POST /users/tokens/refresh`, and `authenticate_devise_api_token!` had no way to restrict the model. The token endpoints now enforce their route's scope, and the helper takes an optional scope (`authenticate_devise_api_token!(:admin_user)`). Covered by `spec/requests/token_owner_state_and_scope_spec.rb`.

### SEC-2 · Medium · No refresh-token rotation invalidation or reuse detection — *resolved 2026-08 (opt-in)*
`TokensService::Refresh` minted a new token but left the presented refresh token fully usable until its own TTL. Fixed with the OAuth2 Security BCP pattern behind `refresh_token.rotation_enabled` (default `false` for backward compatibility): each refresh revokes the presented token (same transaction as the mint), and presenting a rotated/revoked refresh token again revokes the whole token family (`Token#revoke_family!`) and returns `revoked_token`. Default `true` since 1.0. Covered by `spec/requests/refresh_token_rotation_spec.rb` and `spec/services/tokens_service/refresh_spec.rb`.

### SEC-4 · Low · Token uniqueness not enforced by the database — *resolved 2026-08*
The migration template now creates `unique: true` indexes on `access_token` and `refresh_token` (existing installs: add the migration listed in the CHANGELOG), and `TokensService::Create` rescues `ActiveRecord::RecordNotUnique` with a regenerate-and-retry (3 attempts). Covered by `spec/devise/api/token_spec.rb` ("database uniqueness") and `spec/services/tokens_service/create_spec.rb`.

### SEC-5 · Low · Account enumeration via differentiated errors — *resolved 2026-08 (opt-in)*
`paranoid` config flag (default `false`, mirroring Devise's `config.paranoid`): unknown accounts, wrong passwords, and locked/unconfirmed accounts all return the same generic `invalid_authentication` (401) with no lockable/confirmable details. Covered by `spec/requests/paranoid_mode_spec.rb`.

### SEC-7 · Low · Lockable error payload aids brute-force pacing — *resolved 2026-08 (opt-in)*
`error_response.verbose_account_state` config flag (default `true` for compatibility, recommended `false`): when disabled, the `lockable`/`confirmable` metadata blocks (`max_attempts`, `failed_attempts`, `locked_at`, `unlock_at`, …) are omitted from error responses. `paranoid` implies it. Covered by `spec/requests/paranoid_mode_spec.rb`.
