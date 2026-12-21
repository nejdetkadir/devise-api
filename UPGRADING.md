# Upgrading devise-api

## 0.x → 1.0

1.0 is a major release with secure defaults. Work through this list in order; each item says what changed, why, and what to do. The full list of changes is in [CHANGELOG.md](CHANGELOG.md).

### 1. Supported versions

Ruby >= 3.1, Rails >= 7.0, Devise >= 4.8 (use Devise 5 on Rails 8). Upgrade those first.

### 2. Generate and run the upgrade migrations

```bash
rails generate devise_api:upgrade
rails db:migrate
```

Deploy the migrations **together with** devise-api 1.0. They are written for tables created by `devise_api:install` in 0.x.

| Migration | What it does |
|---|---|
| `AddRefreshTokenExpiresInToDeviseApiTokens` | Adds `refresh_token_expires_in`: refresh-token lifetimes are snapshotted per row, so changing `refresh_token.expires_in` no longer re-times issued tokens. Existing rows stay `NULL` and keep following the config. |
| `AddPersonalAccessTokensToDeviseApiTokens` | Adds `kind` (existing rows become `'session'`), `name`, `last_used_at`, and makes `expires_in` nullable, for personal access tokens. |
| `HashDeviseApiTokens` | Replaces the stored raw tokens with their SHA-256 digests (1.0 hashes tokens by default). Existing sessions stay valid and refresh chains stay linked. **Run it exactly once** — digesting twice invalidates every token. An interrupted run changes nothing and can be retried. Irreversible. |

If you cannot run it yet, set `api.hash_tokens = false` to keep storing raw tokens, and plan the migration — plaintext storage means anyone who can read the table holds live credentials.

### 3. Behavior changes to check in your app

- **Tokens are hashed at rest.** `Devise::Api::Token#access_token` / `#refresh_token` now return digests. Read the raw value only right after issuance via `#plaintext_access_token` / `#plaintext_refresh_token`, and look tokens up with `Devise::Api::Token.find_by_access_token(raw)` / `.find_by_refresh_token(raw)` — never `find_by(access_token: raw)`. If you create tokens yourself (factories, seeds), assign `plaintext_access_token:` / `plaintext_refresh_token:` instead of the columns.
- **Inactive owners are rejected.** Tokens of locked/unconfirmed owners (anything not `active_for_authentication?`) get `inactive_resource_owner` (401) and cannot be refreshed; sign-up of a not-yet-active owner returns no tokens. Opt out: `api.require_active_resource_owner = false`.
- **Sign up requires `:registerable`.** `POST /<scope>/tokens/sign_up` now answers `sign_up_disabled` for models without Devise's `:registerable` module (previously any `devise :api` model was self-registrable). Add `:registerable` to models that should accept sign ups.
- **Token endpoints enforce their Devise scope.** With several `devise :api` models, an `AdminUser` token no longer works on `/users/tokens/*`. Scope your own endpoints with `authenticate_devise_api_token!(:user)`.
- **Tokens are only read from the `Authorization` header by default** (`authorization.location` was `:both`). Clients sending `?access_token=` must switch to the header, or set `api.authorization.location = :both` explicitly.
- **Refresh token rotation is on by default** (`refresh_token.rotation_enabled` was `false`). Every refresh revokes the presented refresh token: clients must store the new `refresh_token` from each response, and replaying an old one revokes the whole session family. Opt out with `api.refresh_token.rotation_enabled = false`.
  **Upgrade gotcha (verified on a real 0.3.1 → 1.0 upgrade):** 0.x let clients keep re-using a refresh token they had already refreshed with. After the upgrade, presenting such an already-used refresh token counts as reuse: the request gets `revoked_token` and the whole session family (including the newer tokens) is revoked, so that client is signed out once. Clients that always store the latest `refresh_token` are unaffected. If you have clients that re-use the first refresh token, ship a client fix first or keep `rotation_enabled = false` until they are updated.
- **`failed_attemps` removed** from lockable error payloads; read `failed_attempts`.
- **`::Types` is gone.** Use `Devise::Api::Types` (inside `Devise::Api::BaseService` subclasses `Types::…` keeps working).
- **422 status symbol.** `ErrorResponse#status` returns `:unprocessable_content` on Rack >= 3.1 (HTTP code unchanged).
