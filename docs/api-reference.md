# HTTP API Reference

All endpoints are drawn by `devise_for :<scope>` for any model with the `:api` module. Examples below use `devise_for :users`. Path segment (`tokens`) and controller are customizable — see [extending.md](extending.md).

| Route helper | Verb | Path | Action | Auth required |
|---|---|---|---|---|
| `sign_up_user_tokens` | POST | `/users/tokens/sign_up` | `sign_up` | no |
| `sign_in_user_tokens` | POST | `/users/tokens/sign_in` | `sign_in` | no |
| `refresh_user_tokens` | POST | `/users/tokens/refresh` | `refresh` | refresh token |
| `revoke_user_tokens` | POST | `/users/tokens/revoke` | `revoke` | access token (silently no-ops if absent/invalid) |
| `info_user_tokens` | GET | `/users/tokens/info` | `info` | access token (via `authenticate_devise_api_token!`) |

Tokens are sent per `authorization` config (default `:header`): the `Authorization: Bearer <token>` header; with `:params`/`:both` also an `access_token` query/body param (params win over header under `:both`). The **same extraction** is used for access and refresh tokens — `refresh` expects the *refresh* token in the same slot.

With `refresh_token.rotation_enabled` (default **on**), a successful `refresh` also revokes the presented refresh token, and presenting a rotated/revoked refresh token again revokes its whole token family and returns `revoked_token` (reuse detection).

### Opt-in account endpoints

Drawn only when the scope's model has the Devise module **and** the setting is on (`password_reset.enabled`, `confirmation.enabled`). Controllers: `Devise::Api::PasswordsController`, `Devise::Api::ConfirmationsController` (override with `devise_for :users, controllers: { api_passwords: …, api_confirmations: … }`).

| Route helper | Verb | Path | Request | Response |
|---|---|---|---|---|
| `user_password_reset` | POST | `/users/tokens/password_reset` | `reset_password_keys` (usually `email`) | `202`; `422 password_reset_error` for an unknown account unless `Devise.paranoid`/`api.paranoid` |
| `user_password_reset` | PUT/PATCH | `/users/tokens/password_reset` | `reset_password_token`, `password`, `password_confirmation` | `200` token body when `Devise.sign_in_after_reset_password`, the owner is active and `authorize_token_issuance` allows `:password_reset`; else `204`. `422 password_reset_error` (validation messages) on a bad token/password. On success: unlocks (email unlock strategy, like Devise) and revokes the owner's unrevoked **session** tokens |
| `user_api_confirmation` | POST | `/users/tokens/confirmation` | `confirmation_keys` (usually `email`) | `202`; `422 confirmation_error` (e.g. already confirmed) unless paranoid |
| `user_api_confirmation` | PUT/PATCH | `/users/tokens/confirmation` | `confirmation_token` | `200` with the resource owner object; `422 confirmation_error` on an invalid token |

## Success payloads

Built by `Devise::Api::Responses::TokenResponse` (`lib/devise/api/responses/token_response.rb`).

### Default token body (`sign_in` 200, `refresh` 200, `sign_up` 201)

```json
{
  "token": "<access_token>",
  "refresh_token": "<refresh_token>",
  "expires_in": 3600,
  "token_type": "Bearer",
  "resource_owner": { "id": 1, "email": "a@b.c", "created_at": "...", "updated_at": "..." }
}
```

- `refresh_token` is omitted (`compact`) when `refresh_token.enabled` is `false`.
- `resource_owner` contains `id, email, created_at, updated_at` plus any configured `sign_up.extra_fields` — or whatever `resource_owner_serializer` returns.
- `sign_up` on a confirmable model additionally merges `"confirmable": { "confirmed": <bool>, "message": "<signed_up_but_unconfirmed locale, when unconfirmed>" }`.
- When the new owner is **not active for authentication** (e.g. unconfirmed with `allow_unconfirmed_access_for = 0`, Devise's default) and `require_active_resource_owner` is on (default), `sign_up` returns `201` with only `resource_owner` and `confirmable` — no `token`/`refresh_token`/`expires_in`/`token_type`. No token row is created and trackable is not updated; `after_successful_sign_up` receives `nil` as the token.

### `info` (200)

Returns just the `resource_owner` object (same key set as above).

### `revoke` (204)

Empty body. Returned even when no/invalid token — or a token of another Devise scope, which is left untouched — was supplied (revoke is idempotent-by-design). Owners that are no longer active may still revoke their tokens.

### Scope enforcement

Every `/<scope>/tokens/*` endpoint only accepts tokens whose resource owner is an instance of that scope's model (`resource_class`): an `AdminUser` token is `invalid_token` on `GET /users/tokens/info`, `invalid_refresh_token` on `POST /users/tokens/refresh`, and a no-op on `POST /users/tokens/revoke`.

## Error payload

Built by `Devise::Api::Responses::ErrorResponse` (`lib/devise/api/responses/error_response.rb`):

```json
{
  "error": "<error_type>",
  "error_description": ["human readable message(s)"],
  "lockable":   { "locked": true, "max_attempts": 5, "failed_attempts": 5, "locked_at": "...", "unlock_at": "..." },
  "confirmable": { "confirmed": false, "confirmation_sent_at": "..." }
}
```

- `lockable` / `confirmable` blocks appear **only** for `invalid_authentication` errors on models with those Devise modules (`compact` removes them otherwise), and only while `error_response.verbose_account_state` is `true` (the default) and `paranoid` is `false` — see [configuration.md](configuration.md).
- The misspelled `failed_attemps` key shipped in 0.x was removed in 1.0 — read `failed_attempts`.
- `error_description` comes from `record.errors.full_messages` when a record with validation errors is attached; otherwise from `config/locales/en.yml` under `devise.api.error_response.<error>`. With `paranoid` enabled, `invalid_authentication` always uses the generic message (no locked/unconfirmed specialization).

## Error catalog

Source of truth: `ErrorResponse::ERROR_TYPES` + `#status`. Every symbol must have a locale entry.

| `error` | HTTP status | Raised by / when |
|---|---|---|
| `invalid_authentication` | 401 | `Authenticate` — bad password, locked, or unconfirmed account (description specializes per module state unless `paranoid`); with `paranoid` enabled, also returned when no account matches |
| `invalid_token` | 401 | helpers `authenticate_devise_api_token!` (no/unknown access token, or a token of another scope when a scope is given — always enforced on `info`) |
| `token_issuance_denied` | 401 | `SignIn` / `Refresh` — `authorize_token_issuance` returned `false`/`nil`. When it returns a Symbol, that symbol is the `error` (401) and the description comes from `devise.api.error_response.<symbol>` if the host app defines it, else this type's message |
| `inactive_resource_owner` | 401 | helpers / `refresh` — the token is valid but its owner is not `active_for_authentication?` (locked, unconfirmed, host override). Description specializes to locked/unconfirmed unless `paranoid`. Disabled by `require_active_resource_owner = false` |
| `expired_token` | 401 | helpers — access token past `expires_in` |
| `expired_refresh_token` | 401 | `TokensService::Refresh` — refresh token past `refresh_token.expires_in` |
| `revoked_token` | 401 | helpers / `refresh` — token has `revoked_at`; also the reuse-detection response when `refresh_token.rotation_enabled` revokes a token family |
| `invalid_email` | 400 | `Authenticate` — no resource found and `:email` is one of the model's `authentication_keys` (and `paranoid` is off) |
| `invalid_login` | 400 | `Authenticate` — no resource found and the model authenticates by non-email keys (and `paranoid` is off) |
| `invalid_refresh_token` | 400 | `refresh` action — no/unknown refresh token, or a refresh token of another Devise scope |
| `refresh_token_disabled` | 400 | `refresh` action when `refresh_token.enabled` is false |
| `sign_up_disabled` | 400 | `sign_up` action when `sign_up.enabled` is false, or the scope's model does not include Devise's `:registerable` module |
| `invalid_resource_owner` | 400 | `TokensService::Create` — owner doesn't respond to `access_tokens` (model lacks `:api`) |
| `resource_owner_create_error` | 422 | `SignUp` — model validation failure (description = validation messages) |
| `password_reset_error` | 422 | `PasswordsController` — unknown account (not paranoid) or invalid reset token/password (description = validation messages) |
| `confirmation_error` | 422 | `ConfirmationsController` — unknown/already confirmed account (not paranoid) or invalid confirmation token |
| `devise_api_token_create_error` | 422 | `TokensService::Create` — token row failed to save |
| `devise_api_token_revoke_error` | 422 | `TokensService::Revoke` — update failed |

422 responses use the `:unprocessable_content` status symbol on Rack >= 3.1 and `:unprocessable_entity` on Rack 2.2 (Rails 7.0) — `ErrorResponse#status` returns whichever the running Rack supports (`ErrorResponse::UNPROCESSABLE_STATUS`); the HTTP code is 422 either way.

## Accepted parameters

Both actions go through Devise's parameter sanitizer (`devise_parameter_sanitizer`), exactly like Devise's own controllers:

- **sign_in**: `devise_parameter_sanitizer.sanitize(:sign_in)` — authentication keys (usually `email`) + `password`, `remember_me`, plus anything added with `devise_parameter_sanitizer.permit(:sign_in, keys: [...])`.
- **sign_up**: `devise_parameter_sanitizer.sanitize(:sign_up)` — authentication keys + `password`, `password_confirmation`, plus `permit(:sign_up, keys: [...])` additions — merged with `Devise.api.config.sign_up.extra_fields`.
- Credentials may be sent at the top level (`{ "email": …, "password": … }`) or nested under the scope (`{ "user": { … } }`); top-level params are nested under the scope before sanitizing. Anything not permitted is dropped. Custom sanitizer classes (an overridden `devise_parameter_sanitizer`) apply too.

## Devise module interplay

| Devise module on the model | Effect |
|---|---|
| `trackable` | `sign_in`/`sign_up` call `update_tracked_fields!(request)` |
| `lockable` | failed sign-ins increment `failed_attempts` (via `valid_for_authentication?`); lock state reported in error payload; successful sign-in resets attempts |
| `confirmable` | inactive (unconfirmed) users get no tokens at sign **up** (201 + confirmable notice), cannot sign **in** (`invalid_authentication` with unconfirmed description), and existing tokens are rejected (`inactive_resource_owner`) |
| any `active_for_authentication?` override | honored on every authenticated request and on `refresh` (`inactive_resource_owner`) |
