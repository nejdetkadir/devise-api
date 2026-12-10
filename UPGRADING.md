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
| `HashDeviseApiTokens` | Replaces the stored raw tokens with their SHA-256 digests (1.0 hashes tokens by default). Existing sessions stay valid and refresh chains stay linked. **Run it exactly once** — digesting twice invalidates every token. Irreversible. |

If you cannot run it yet, set `api.hash_tokens = false` to keep storing raw tokens, and plan the migration — plaintext storage means anyone who can read the table holds live credentials.

### 3. Behavior changes to check in your app

- **Tokens are hashed at rest.** `Devise::Api::Token#access_token` / `#refresh_token` now return digests. Read the raw value only right after issuance via `#plaintext_access_token` / `#plaintext_refresh_token`, and look tokens up with `Devise::Api::Token.find_by_access_token(raw)` / `.find_by_refresh_token(raw)` — never `find_by(access_token: raw)`. If you create tokens yourself (factories, seeds), assign `plaintext_access_token:` / `plaintext_refresh_token:` instead of the columns.
- **Inactive owners are rejected.** Tokens of locked/unconfirmed owners (anything not `active_for_authentication?`) get `inactive_resource_owner` (401) and cannot be refreshed; sign-up of a not-yet-active owner returns no tokens. Opt out: `api.require_active_resource_owner = false`.
- **Token endpoints enforce their Devise scope.** With several `devise :api` models, an `AdminUser` token no longer works on `/users/tokens/*`. Scope your own endpoints with `authenticate_devise_api_token!(:user)`.
- **`::Types` is gone.** Use `Devise::Api::Types` (inside `Devise::Api::BaseService` subclasses `Types::…` keeps working).
- **422 status symbol.** `ErrorResponse#status` returns `:unprocessable_content` on Rack >= 3.1 (HTTP code unchanged).
