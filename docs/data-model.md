# Data Model

One table, one model: `Devise::Api::Token` (`app/models/devise/api/token.rb`, autoloaded by the engine) backed by `devise_api_tokens`. The resource owner (User, Customer, …) is polymorphic, so multiple Devise models share the table.

## Schema

From the generator template (`lib/devise/api/generators/templates/migration.rb.erb`); primary/foreign key types follow the host app's generator config (UUID-safe):

| Column | Type | Null | Index | Notes |
|---|---|---|---|---|
| `resource_owner_type` / `resource_owner_id` | string / fk | no | composite | polymorphic owner |
| `access_token` | string | no | yes, **unique** | SHA-256 hex digest of the access token (raw value when `hash_tokens` is off) |
| `refresh_token` | string | yes | yes, **unique** | digest of the refresh token; `nil` when refresh disabled |
| `expires_in` | integer | yes | — | access-token TTL in seconds, snapshotted at creation; `NULL` only for personal tokens that never expire |
| `refresh_token_expires_in` | integer | yes | — | refresh-token TTL in seconds, snapshotted at creation (`NULL` when refresh is disabled, or for rows created before 1.0 — those use the current config) |
| `revoked_at` | datetime | yes | — | non-nil ⇒ revoked |
| `previous_refresh_token` | string | yes | yes | the (digested) refresh token this row was minted from |
| `kind` | string | no | — | `'session'` (sign in / sign up / refresh) or `'personal'` (personal access token) |
| `name` | string | yes | — | label of a personal token (required for `kind: 'personal'`) |
| `last_used_at` | datetime | yes | — | last authenticated use of a personal token (written at most every 5 minutes) |
| `created_at` / `updated_at` | datetime | no | — | expiry math is based on `created_at` |

Uniqueness is enforced in three layers: unique DB indexes on `access_token`/`refresh_token` (the backstop), ActiveRecord uniqueness validations, and generate-and-retry loops (`generate_uniq_access_token` / `generate_uniq_refresh_token`). If a concurrent insert still hits the index, `TokensService::Create` rescues `ActiveRecord::RecordNotUnique` and retries with a fresh token (up to 3 attempts). Installs created before the unique indexes shipped should add them via migration (see CHANGELOG).

## Token secrets at rest

`Devise::Api::TokenSecrets` (included in `Token`) owns the hashing. With `api.hash_tokens` (default) the three token columns hold `OpenSSL::Digest::SHA256.hexdigest(raw)`:

- Issue: `TokensService::Create` assigns `plaintext_access_token=` / `plaintext_refresh_token=`, which store the digest and keep the raw value in memory; `TokenResponse` reads `#plaintext_*`. A reloaded row no longer knows its raw tokens.
- Look up: `Token.find_by_access_token(raw)` / `.find_by_refresh_token(raw)` digest first (used by the controller helpers). `find_by(access_token: raw)` finds nothing.
- Chains keep working because `previous_refresh_token` is copied from the parent's (digested) `refresh_token` column.
- Plain SHA-256 (no salt/HMAC) is enough because tokens are long random strings (60-char `friendly_token`), not guessable passwords; it is what makes indexed lookup possible.
- Existing 0.x rows are digested in place by the `devise_api:upgrade` migration (see [UPGRADING.md](../UPGRADING.md)). `hash_tokens = false` keeps raw storage.

## Personal access tokens

`Devise::Api::PersonalTokens` (included in `Token`): `kind: 'personal'` rows created by `resource_owner.create_devise_api_personal_token!(name:, expires_in: nil)`. No refresh token (so `/refresh` rejects them as `invalid_refresh_token`), `expires_in` may be `NULL` (never expires — `expired?` already treats a missing TTL as non-expiring), `name` required, `last_used_at` maintained by `record_use!` from the helpers and the Warden strategy (throttled by `LAST_USED_RESOLUTION`, 5 minutes). Scopes: `Token.personal`, `Token.sessions`. Fine-grained permission scopes are not part of 1.0 (see roadmap).

## Entity relationships

```mermaid
erDiagram
    RESOURCE_OWNER ||--o{ DEVISE_API_TOKEN : "has_many :access_tokens (dependent: destroy)"
    DEVISE_API_TOKEN |o--o{ DEVISE_API_TOKEN : "previous_refresh -> refreshes"

    DEVISE_API_TOKEN {
        string access_token
        string refresh_token
        int expires_in
        datetime revoked_at
        string previous_refresh_token
    }
```

The self-reference is keyed on token *strings*, not ids: `belongs_to :previous_refresh` joins `previous_refresh_token → refresh_token`; `has_many :refreshes` is the inverse. A refresh chain is therefore walkable in both directions.

## Token lifecycle

```mermaid
stateDiagram-v2
    [*] --> active : sign_in / sign_up / refresh (TokensService::Create)
    active --> expired : now > created_at + expires_in
    active --> revoked : revoke (revoked_at set)
    expired --> refreshable : refresh_token still valid
    note right of refreshable
        refresh mints a NEW row with
        previous_refresh_token = old refresh_token.
        Default (rotation_enabled): the old row is revoked.
        With rotation disabled: the old row is NOT revoked.
    end note
    refreshable --> [*]
```

Predicates on `Token`:

- `expired?` — `Time.current > created_at + expires_in.seconds`, unless `access_token.expires_in_infinite.(owner)`. The per-row `expires_in` snapshot means config changes only affect *new* tokens.
- `refresh_token_expired?` — `Time.current > created_at + refresh_token_expires_in`, unless infinite. The lifetime is snapshotted per row like `expires_in`, so config changes only affect new tokens; rows from before 1.0 (`NULL`) fall back to the current `refresh_token.expires_in`.
- `revoked?` — `revoked_at.present?`. `active?` = not expired and not revoked.

Mutators: `revoke!` (stamps `revoked_at`, idempotent) and `revoke_family!` (walks to the chain root via `previous_refresh`, then revokes the root and every descendant via `refreshes` — used by refresh-token reuse detection).

The model also filters `access_token`/`refresh_token`/`previous_refresh_token` from `#inspect` via `filter_attributes`, and the engine adds the same keys to the host app's `filter_parameters` (request-log redaction). Raw SQL logging can still print token values.

## Refresh semantics (important)

`TokensService::Refresh`:

1. Controller finds the row by `refresh_token` column; rejects unknown (`invalid_refresh_token`, 400) or revoked (`revoked_token`, 401) tokens.
2. With `refresh_token.rotation_enabled` (default), a presented token that is revoked **or already has `refreshes`** is treated as reuse: the whole family is revoked (`revoke_family!`) and `revoked_token` is returned.
3. Service rejects if `refresh_token_expired?` (`expired_refresh_token`).
4. Otherwise mints a **new** token row (`previous_refresh_token` = the presented refresh token) and returns it. With rotation enabled, the presented token is revoked in the same transaction.
5. **With rotation disabled** (`rotation_enabled = false`) the old row keeps its state: its access token stays usable until its own expiry, and its refresh token **can be presented again** until the refresh-token TTL passes — see [analysis/security-review.md](analysis/security-review.md) (SEC-2, resolved via the opt-in flag).

Revoking (`TokensService::Revoke`) only stamps `revoked_at` on the *presented access token's row* — not the whole chain, and not other sessions.

## Cleanup

Dead rows are only removed when you prune them (or when the owner is destroyed — `dependent: :destroy`). `Devise::Api::Token.prune!` (`Devise::Api::TokenPruning`) / `rake devise_api:tokens:prune` delete rows whose access token **and** refresh token (if any) are past their lifetimes:

- lifetimes come from each row's `expires_in` / `refresh_token_expires_in` snapshots (config fallback for pre-1.0 rows); owners for whom an `expires_in_infinite` proc returns true are skipped;
- revoked rows are kept until their refresh lifetime passes, because refresh-token reuse detection relies on finding them;
- the query is portable SQL (one `created_at` cutoff per distinct lifetime group) and deletes in batches (`batch_size:`) without callbacks.

Schedule it (cron, `solid_queue` recurring task, sidekiq-cron, …), e.g. daily.
