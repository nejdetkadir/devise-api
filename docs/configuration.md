# Configuration Reference

All settings live on the single global `Devise.api.config`, a `Dry::Configurable` tree defined in `lib/devise/api/configuration.rb`. Host apps configure it inside `Devise.setup`:

```ruby
# config/initializers/devise.rb
Devise.setup do |config|
  config.api.configure do |api|
    api.access_token.expires_in = 30.minutes
  end
end
```

Most settings are read **at use time** — changing them (e.g. in a test) takes effect immediately. Read once, so set them in the initializer:

- `base_controller` — superclass of the controllers, resolved when they are first loaded;
- `base_token_model` — class name used by associations, resolved when the models load;
- `password_reset.enabled` / `confirmation.enabled` — consulted when routes are drawn.

## `access_token`

| Setting | Default | Type | Consumed by |
|---|---|---|---|
| `expires_in` | `1.hour` | `ActiveSupport::Duration` | `TokensService::Create` (stored per-row as integer seconds), `Token#expired?` via stored `expires_in` |
| `expires_in_infinite` | `proc { \|owner\| false }` | proc → bool | `Token#expired?` (skips expiry check) and the `expires_in` presence validation |
| `generator` | `proc { \|owner\| Devise.friendly_token(60) }` | proc → String | `Token.generate_uniq_access_token` (looped until unique) |

## `refresh_token`

| Setting | Default | Type | Consumed by |
|---|---|---|---|
| `enabled` | `true` | bool | refresh action gate, `refresh_token` presence validation, `TokenResponse` (omits field), `Token.generate_uniq_refresh_token` (returns `nil` when disabled) |
| `expires_in` | `1.week` | Duration | `TokensService::Create` (snapshotted per row in `refresh_token_expires_in`), `Token#refresh_token_expired?` (`created_at + refresh_token_expires_in`; rows without a snapshot — created before 1.0 — use the current config) |
| `expires_in_infinite` | `proc { \|owner\| false }` | proc → bool | `Token#refresh_token_expired?` |
| `generator` | `proc { \|owner\| Devise.friendly_token(60) }` | proc → String | `Token.generate_uniq_refresh_token` |
| `rotation_enabled` | `true` | bool | `TokensService::Refresh` (revokes the presented token in the same transaction as minting the new one) and the `refresh` action's reuse detection (a rotated/revoked refresh token presented again triggers `Token#revoke_family!`) |

## `sign_up`

| Setting | Default | Consumed by |
|---|---|---|
| `enabled` | `true` | `sign_up` action gate (→ `sign_up_disabled` error). Sign up additionally requires the model's `:registerable` module |
| `extra_fields` | `[]` | permitted sign-up params **and** extra keys in the `resource_owner` response object (both directions!). To permit without echoing, use `devise_parameter_sanitizer.permit(:sign_up, keys: [...])` — `Devise::Api::TokenParams` honors it |

## `resource_owner_serializer`

| Setting | Default | Consumed by |
|---|---|---|
| `resource_owner_serializer` | `nil` | `TokenResponse#default_resource_owner` — `->(resource_owner, request) { Hash }` replaces the `resource_owner` object in sign in / sign up / refresh bodies and the whole `info` body. `nil` renders `id, email, created_at, updated_at` + `sign_up.extra_fields`. `request` is `nil` when a response is built outside a controller. |

## `error_response`

| Setting | Default | Consumed by |
|---|---|---|
| `verbose_account_state` | `true` | `ErrorResponse` — when `false`, the `lockable`/`confirmable` metadata blocks are omitted from error bodies (the locked/unconfirmed `error_description` specialization is kept) |

## `paranoid`

| Setting | Default | Consumed by |
|---|---|---|
| `paranoid` | `false` | `Authenticate` (unknown account returns `invalid_authentication` instead of `invalid_email`/`invalid_login`) and `ErrorResponse` (always the generic description, never lockable/confirmable details). Mirrors Devise's `config.paranoid`: makes existent and non-existent accounts indistinguishable to callers. |

## `hash_tokens`

| Setting | Default | Consumed by |
|---|---|---|
| `hash_tokens` | `true` | `TokenSecrets` (`token_digest`, `find_by_*_token`, `plaintext_*` readers/writers) and the generators' uniqueness checks. `true` stores SHA-256 digests; `false` stores raw tokens (pre-1.0). Switching an existing install to `true` requires the `devise_api:upgrade` hashing migration first. |

## `require_active_resource_owner`

| Setting | Default | Consumed by |
|---|---|---|
| `require_active_resource_owner` | `true` | `authenticate_devise_api_token!` and the `refresh` action (reject with `inactive_resource_owner` when the owner is not `active_for_authentication?`), and `ResourceOwnerService::SignUp` (no token for a not-yet-active owner). `false` restores the pre-1.0 behavior where tokens kept working for locked/unconfirmed owners. |

## `authorize_token_issuance`

| Setting | Default | Consumed by |
|---|---|---|
| `authorize_token_issuance` | `proc { \|owner, action, request\| true }` | `BaseService#authorize_token_issuance`, called by `SignIn` (after `Authenticate`), `Refresh` (after the expiry check, before minting/rotating) and `SignUp` (after the account is saved). `true` issues the token; `false`/`nil` → `token_issuance_denied` (401); a Symbol → that error code (401, description from `devise.api.error_response.<code>` if defined, else the generic denial). `action` is `:sign_in`, `:sign_up`, `:refresh` or `:password_reset`; `request` is `nil` outside a controller. A refused sign-up keeps the account and returns it without tokens. |

## `password_reset` / `confirmation`

| Setting | Default | Consumed by |
|---|---|---|
| `password_reset.enabled` | `false` | `Mapper#devise_api_account_routes` — draws `POST/PUT /<scope>/tokens/password_reset` for `:recoverable` models (`Devise::Api::PasswordsController`) |
| `confirmation.enabled` | `false` | draws `POST/PUT /<scope>/tokens/confirmation` for `:confirmable` models (`Devise::Api::ConfirmationsController`) |

Routes are drawn at boot, so set these in the initializer (not at request time).

## `authorization`

| Setting | Default | Consumed by |
|---|---|---|
| `key` | `'Authorization'` | header name read by `extract_devise_api_token_from_headers` |
| `scheme` | `'Bearer'` | prefix stripped from the header; echoed as `token_type` in responses |
| `location` | `:header` | `:header`, `:params`, or `:both` (params win); anything else raises `ArgumentError`. Params-based tokens end up in access logs and `Referer` headers — keep `:header` unless a client cannot send headers |
| `params_key` | `'access_token'` | param name read by `extract_devise_api_token_from_params` |

## `warden_strategy`

| Setting | Default | Consumed by |
|---|---|---|
| `warden_strategy` | `false` | `Devise::Api::Strategies::Token#valid?` — when `true`, the `:devise_api_token` Warden strategy (registered for every `:api` scope) authenticates requests carrying an access token, so `authenticate_<scope>!`, `current_<scope>` and `<scope>_signed_in?` work with tokens. `store?` is false (no session) and `devise.skip_trackable` is set. |

## Base classes (string names, `constantize`d at use sites)

| Setting | Default | Notes |
|---|---|---|
| `base_token_model` | `'Devise::Api::Token'` | Used for the `has_many :access_tokens` class name, all token lookups, association class names inside `Token` itself, and uniqueness checks in the generators. Subclass `Devise::Api::Token` and point this at it. |
| `base_controller` | `'::DeviseController'` | Superclass of `TokensController`, resolved **at class-definition time** — must be set before the controller is first loaded. |

## Lifecycle callbacks

All default to no-op procs. Called by `TokensController` around each action:

| Setting | Signature | Timing |
|---|---|---|
| `before_sign_in` | `(params, request, resource_class)` | before `SignIn` service |
| `before_sign_up` | `(params, request, resource_class)` | after the enabled-gate, before `SignUp` service |
| `before_refresh` | `(token, request)` | after token found & not revoked, before `Refresh` service |
| `before_revoke` | `(token, request)` | before `Revoke` service (token may be `nil`) |
| `after_successful_sign_in` | `(resource_owner, token, request)` | after success, before render |
| `after_successful_sign_up` | `(resource_owner, token, request)` | after success, before render |
| `after_successful_refresh` | `(resource_owner, token, request)` | after success, before render |
| `after_successful_revoke` | `(resource_owner_or_nil, token, request)` | after success, before render |

`before_*` return values are ignored — they cannot halt the request (raise if you need to abort, or use a controller `before_action` in a subclassed controller).
