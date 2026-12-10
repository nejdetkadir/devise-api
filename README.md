# devise-api

Token-based API authentication for [Devise](https://github.com/heartcombo/devise). Opaque access + refresh tokens, one `devise :api` module, and (opt-in) the familiar `authenticate_user!` / `current_user`.

[![Gem Version](https://badge.fury.io/rb/devise-api.svg)](https://badge.fury.io/rb/devise-api)
![test](https://github.com/nejdetkadir/devise-api/actions/workflows/test.yml/badge.svg?branch=main)
![rubocop](https://github.com/nejdetkadir/devise-api/actions/workflows/rubocop.yml/badge.svg?branch=main)
[![Ruby Style Guide](https://img.shields.io/badge/code_style-rubocop-brightgreen.svg)](https://github.com/rubocop/rubocop)
![Ruby Version](https://img.shields.io/badge/ruby_version->=_3.1-blue.svg)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

`devise-api` is a Rails engine that plugs into Devise's own extension mechanism. Add `:api` to your Devise model and you get sign-up, sign-in, token refresh, revocation, and an authenticated info endpoint — plus controller helpers (`authenticate_devise_api_token!`, `current_devise_api_user`) for protecting the rest of your API.

**Highlights**

- 🔑 **Opaque access + refresh tokens** stored in your database — revocable at any time, no JWT invalidation headaches
- 🔁 **Refresh token rotation** with reuse detection (a replayed rotated token revokes the whole token family)
- 🧩 **Plays well with Devise modules** — `lockable`, `confirmable`, `trackable` are detected and honored automatically
- ⚙️ **Fully configurable** — token TTLs and generators, paranoid mode, header/params extraction, per-action callbacks, and swappable base classes for the token model and controller
- 🧱 **Service objects built on dry-monads** — every endpoint delegates to a composable, overridable service
- 📚 **Documented for humans and AI agents** — [`docs/`](docs/README.md) holds contractual architecture, API, and configuration references

## Table of contents

- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Endpoints](#endpoints)
- [Protecting your own endpoints](#protecting-your-own-endpoints)
- [Response payloads](#response-payloads)
- [Configuration](#configuration)
- [Housekeeping](#housekeeping)
- [Security checklist](#security-checklist)
- [Devise module compatibility](#devise-module-compatibility)
- [Customization](#customization)
- [Documentation](#documentation)
- [Development](#development)
- [Contributing](#contributing)
- [License](#license)

## How it works

A client signs in once, then uses a short-lived access token per request and a longer-lived refresh token to get new access tokens without re-sending credentials:

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant API as Your Rails API
    participant DB as devise_api_tokens

    Client->>API: POST /users/tokens/sign_in (email + password)
    API->>DB: create token pair
    API-->>Client: 200 { token, refresh_token, expires_in, resource_owner }

    loop While access token is valid
        Client->>API: GET /your/endpoints (Authorization: Bearer <access token>)
        API-->>Client: 200 your data
    end

    Client->>API: GET /your/endpoints (expired access token)
    API-->>Client: 401 { "error": "expired_token" }

    Client->>API: POST /users/tokens/refresh (Authorization: Bearer <refresh token>)
    API->>DB: mint new pair (rotation: revoke presented token)
    API-->>Client: 200 { token, refresh_token, ... }

    Client->>API: POST /users/tokens/revoke (Authorization: Bearer <access token>)
    API->>DB: mark revoked
    API-->>Client: 204 No Content
```

Tokens are opaque random strings (`Devise.friendly_token` by default), stored as SHA-256 digests in a `devise_api_tokens` table with a polymorphic `resource_owner`, so one table serves any number of Devise scopes (`User`, `Customer`, …). A token is **active** only while it is neither expired nor revoked:

```mermaid
stateDiagram-v2
    [*] --> Active: sign_up / sign_in / refresh
    Active --> Expired: access_token.expires_in elapses
    Active --> Revoked: POST /tokens/revoke
    Active --> Revoked: rotation on refresh
    Expired --> [*]: refresh (mints a new pair)
    Revoked --> [*]
    note right of Revoked
        Reuse detection: presenting a rotated
        refresh token again revokes the
        entire token family
    end note
```

For the full component map and request lifecycle diagrams, see [docs/architecture.md](docs/architecture.md).

## Requirements

| Dependency | Version |
|---|---|
| Ruby | >= 3.1 |
| Rails | >= 7.0 |
| Devise | >= 4.8 (use Devise 5 on Rails 8) |

Every supported Rails line (7.0, 7.1, 7.2, 8.0, 8.1) runs the full test suite in CI.

## Quick start

> New to devise-api? The [Getting started tutorial](docs/tutorials/getting-started.md) walks through a complete API, including tests.


**1. Install the gem**

```bash
bundle add devise-api
```

Or track `main` from your Gemfile:

```ruby
gem 'devise-api', github: 'nejdetkadir/devise-api', branch: 'main'
```

**2. Generate the migration and locales**

```bash
rails generate devise_api:install
rails db:migrate
```

This copies a migration for the `devise_api_tokens` table and the locale file `config/locales/devise_api.en.yml` into your app.

**3. Add the `:api` module to your Devise model**

```ruby
class User < ApplicationRecord
  devise :database_authenticatable,
         :registerable,
         :recoverable,
         :rememberable,
         :validatable,
         :api # <--- add this
end
```

That's it — your existing `devise_for :users` in `config/routes.rb` now draws the token endpoints automatically.

**4. Try it**

```bash
curl -X POST http://localhost:3000/users/tokens/sign_in \
  -H 'Content-Type: application/json' \
  -d '{ "email": "test@example.com", "password": "123456" }'
```

```json
{
  "token": "ACCESS_TOKEN",
  "refresh_token": "REFRESH_TOKEN",
  "expires_in": 3600,
  "token_type": "Bearer",
  "resource_owner": { "id": 1, "email": "test@example.com", "created_at": "...", "updated_at": "..." }
}
```

Upgrading from 0.x? Follow [UPGRADING.md](UPGRADING.md).

## Endpoints

Drawn under `/<scope>/tokens` for every Devise scope whose model includes `:api` (examples use `devise_for :users`):

| Verb | Path | Purpose | Auth |
|---|---|---|---|
| `POST` | `/users/tokens/sign_up` | Register and get a token pair | — |
| `POST` | `/users/tokens/sign_in` | Authenticate and get a token pair | — |
| `POST` | `/users/tokens/refresh` | Exchange a refresh token for a new pair | refresh token |
| `POST` | `/users/tokens/revoke` | Revoke the presented token | access token |
| `GET` | `/users/tokens/info` | Current resource owner details | access token |

All tokens — including the refresh token for `/refresh` — travel in the same slot: the `Authorization: Bearer <token>` header (default), or an `access_token` param when `authorization.location` is `:params`/`:both` (see [Configuration](#configuration)).

```bash
# Sign up
curl -X POST http://localhost:3000/users/tokens/sign_up \
  -H 'Content-Type: application/json' \
  -d '{ "email": "test@example.com", "password": "123456" }'

# Refresh (note: the REFRESH token goes in the Authorization header)
curl -X POST http://localhost:3000/users/tokens/refresh \
  -H 'Authorization: Bearer REFRESH_TOKEN'

# Revoke
curl -X POST http://localhost:3000/users/tokens/revoke \
  -H 'Authorization: Bearer ACCESS_TOKEN'

# Info
curl http://localhost:3000/users/tokens/info \
  -H 'Authorization: Bearer ACCESS_TOKEN'
```

Route paths and the controller are customizable through the standard `devise_for` options:

```ruby
# config/routes.rb
Rails.application.routes.draw do
  devise_for :customers, controllers: { tokens: 'customers/api/tokens' }
end
```

### Password reset & confirmation over JSON (opt-in)

For `:recoverable` / `:confirmable` models, enable JSON endpoints next to the token endpoints:

```ruby
api.password_reset.enabled = true
api.confirmation.enabled = true
```

| Verb | Path | Purpose |
|---|---|---|
| `POST` | `/users/tokens/password_reset` | Email reset instructions (`{ "email": … }`) → `202` (always `202` when paranoid) |
| `PUT` | `/users/tokens/password_reset` | `{ reset_password_token, password, password_confirmation }` → new token pair (`200`), or `204` when Devise's `sign_in_after_reset_password` is off. Revokes the user's existing session tokens |
| `POST` | `/users/tokens/confirmation` | Resend confirmation instructions → `202` |
| `PUT` | `/users/tokens/confirmation` | `{ confirmation_token }` → `200` with the resource owner (sign in afterwards, like Devise) |

The emails are Devise's own; for an SPA or mobile app, point the links in `devise/mailer/reset_password_instructions` / `confirmation_instructions` at your frontend (which then calls these endpoints) instead of Devise's HTML routes — e.g. `"#{ENV['FRONTEND_URL']}/reset-password?token=#{@token}"`.

## Protecting your own endpoints

The gem mixes three helpers into **every** controller:

| Helper | Returns |
|---|---|
| `authenticate_devise_api_token!(scope = nil)` | Renders a 401 error response unless a valid, unexpired, unrevoked access token is presented **and its owner is active for authentication** (not locked/unconfirmed). Pass a Devise scope (`:user`) or model class to accept only that model's tokens |
| `current_devise_api_token` | The active `Devise::Api::Token` (or `nil`) |
| `current_devise_api_user` | The token's resource owner (or `nil`) — works for any scope, despite the name |

### Use Devise's own helpers (`authenticate_user!`, `current_user`)

Turn on the Warden strategy and Devise's helpers — and everything built on them (Pundit, PaperTrail's `user_for_paper_trail`, `user_signed_in?`) — accept access tokens:

```ruby
api.warden_strategy = true
```

```ruby
class Api::V1::OrdersController < ApplicationController
  before_action :authenticate_user!

  def index
    render json: current_user.orders
  end
end
```

The strategy never writes the user into the session, does not count API requests as trackable sign-ins, and applies the same checks as `authenticate_devise_api_token!` (scope, expiry, revocation, active owner). Failures go through Devise's failure app (`401 {"error": "..."}`) instead of devise-api's error payload. It is off by default; web sessions keep working side by side.

With more than one `devise :api` model (e.g. `User` and `AdminUser`), scope the check — `before_action -> { authenticate_devise_api_token!(:admin_user) }` — otherwise any model's token is accepted. The gem's own `/<scope>/tokens/*` endpoints always enforce their scope.

```ruby
# app/controllers/api/v1/orders_controller.rb
class Api::V1::OrdersController < ApplicationController
  skip_before_action :verify_authenticity_token, raise: false
  before_action :authenticate_devise_api_token!

  def index
    render json: current_devise_api_user.orders, status: :ok
  end

  def show
    order = current_devise_api_token.resource_owner.orders.find(params[:id])
    render json: order, status: :ok
  end
end
```

### Issue tokens yourself

Seeds, an OmniAuth callback, an admin "log in as" — anything server-side can mint a pair:

```ruby
token = user.create_devise_api_token!
token.plaintext_access_token  # raw values are only available right now (they are stored hashed)
token.plaintext_refresh_token
```

### Personal access tokens

Long-lived, named tokens for scripts, CLIs and integrations — no refresh token, optional expiry, individually revocable:

```ruby
token = current_user.create_devise_api_personal_token!(name: 'CI deploys', expires_in: 90.days) # nil = never expires
token.plaintext_access_token # show it once — it is stored hashed

current_user.access_tokens.personal  # list (name, created_at, last_used_at, expires_in)
token.revoke!
```

They authenticate exactly like access tokens (same header, scope, revocation and active-owner checks); `current_devise_api_token.personal?` tells them apart if an endpoint should only accept session tokens. `last_used_at` is updated at most every 5 minutes. Pruning never removes non-expiring personal tokens.

### Testing your API

```ruby
# spec/rails_helper.rb
require 'devise/api/test_helpers'
RSpec.configure { |config| config.include Devise::Api::TestHelpers, type: :request }

# spec/requests/orders_spec.rb
get '/api/v1/orders', headers: devise_api_auth_headers(user)
```

`devise_api_auth_headers(user)` issues a token and returns the `Authorization` header (honoring your configured header name and scheme). Pass `token:` to reuse one from `create_devise_api_token!`, and `token_type: :refresh_token` for refresh requests. For Minitest, `include Devise::Api::TestHelpers` in `ActionDispatch::IntegrationTest`.

## Response payloads

**Success** (`sign_in` 200, `sign_up` 201, `refresh` 200):

```json
{
  "token": "...",
  "refresh_token": "...",
  "expires_in": 3600,
  "token_type": "Bearer",
  "resource_owner": { "id": 1, "email": "...", "created_at": "...", "updated_at": "..." }
}
```

`info` returns just the `resource_owner` object; `revoke` returns `204 No Content`.

**Errors** are consistent JSON with a symbolic type and human-readable descriptions (translated via i18n):

```json
{
  "error": "expired_token",
  "error_description": ["Token has expired"]
}
```

Common error types: `invalid_authentication` (401), `invalid_token` (401), `inactive_resource_owner` (401), `token_issuance_denied` (401), `password_reset_error` (422), `confirmation_error` (422), `expired_token` (401), `revoked_token` (401), `expired_refresh_token` (401), `invalid_refresh_token` (400), `sign_up_disabled` (400), `resource_owner_create_error` (422). The complete catalog — every type, status, and trigger — lives in [docs/api-reference.md](docs/api-reference.md).

## Configuration

Everything is configured on a single global inside `Devise.setup`. All values shown are the defaults:

```ruby
# config/initializers/devise.rb
Devise.setup do |config|
  config.api.configure do |api|
    # Access token
    api.access_token.expires_in = 1.hour
    api.access_token.expires_in_infinite = ->(_resource_owner) { false }
    api.access_token.generator = ->(_resource_owner) { Devise.friendly_token(60) }

    # Refresh token
    api.refresh_token.enabled = true
    api.refresh_token.expires_in = 1.week
    api.refresh_token.expires_in_infinite = ->(_resource_owner) { false }
    api.refresh_token.generator = ->(_resource_owner) { Devise.friendly_token(60) }
    api.refresh_token.rotation_enabled = true # revoke the presented refresh token on refresh; replay revokes the family

    # Responses
    api.resource_owner_serializer = nil # ->(resource_owner, request) { {...} } shapes `resource_owner`

    # JSON account endpoints (:recoverable / :confirmable models)
    api.password_reset.enabled = false
    api.confirmation.enabled = false

    # Sign up
    api.sign_up.enabled = true
    api.sign_up.extra_fields = [] # e.g. %i[first_name last_name] — writable at sign-up AND echoed in responses
                                  # (to only permit, use devise_parameter_sanitizer — see Customization)

    # Error responses
    api.error_response.verbose_account_state = true # false hides lockable/confirmable details from errors
    api.paranoid = false # true makes unknown accounts indistinguishable from wrong passwords
    api.hash_tokens = true # store SHA-256 digests; raw tokens are only returned once, at issuance
    api.require_active_resource_owner = true # only issue/accept tokens for owners Devise considers active
    api.authorize_token_issuance = ->(resource_owner, action, request) { true } # veto sign in/up/refresh (e.g. 2FA)

    # Token extraction
    api.authorization.key = 'Authorization'
    api.authorization.scheme = 'Bearer'
    api.authorization.location = :header # :header, :params, or :both (params win) — params leak into logs
    api.authorization.params_key = 'access_token'

    # Devise integration
    api.warden_strategy = false # true: authenticate_user! / current_user accept access tokens

    # Base classes (string names, constantized lazily — point at your own subclasses)
    api.base_token_model = 'Devise::Api::Token'
    api.base_controller = '::DeviseController'

    # Lifecycle hooks (all default to no-ops)
    api.before_sign_in  = ->(params, request, resource_class) {}
    api.before_sign_up  = ->(params, request, resource_class) {}
    api.before_refresh  = ->(token, request) {}
    api.before_revoke   = ->(token, request) {}
    api.after_successful_sign_in = ->(resource_owner, token, request) {}
    api.after_successful_sign_up = ->(resource_owner, token, request) {}
    api.after_successful_refresh = ->(resource_owner, token, request) {}
    api.after_successful_revoke  = ->(resource_owner, token, request) {}
  end
end
```

Most settings are read at use time, so changing them takes effect immediately (handy in tests). The exceptions are read once: `base_controller` (when `TokensController` loads), `base_token_model` (when the models load) and `password_reset.enabled` / `confirmation.enabled` (when routes are drawn) — set those in the initializer. The full reference with types, defaults, and exactly which code consumes each setting is in [docs/configuration.md](docs/configuration.md).

## Housekeeping

Expired and revoked token rows stay in `devise_api_tokens` until you prune them. Schedule this (daily is plenty):

```bash
bin/rails devise_api:tokens:prune   # or Devise::Api::Token.prune! from a job
```

It only deletes rows whose access **and** refresh tokens have both expired (revoked rows are kept that long for refresh-token reuse detection) and never touches owners with infinite lifetimes.

## Security checklist

Recommended production settings and guardrails:

- ✅ **Tokens travel in the `Authorization` header only** (default `authorization.location = :header`). Only switch to `:params`/`:both` if a client truly cannot send headers: URLs leak into server logs, browser history, and `Referer` headers.
- ✅ **Refresh token rotation is on** (default `refresh_token.rotation_enabled = true`). Each refresh revokes the presented refresh token, and replaying a rotated token revokes the entire token family (reuse detection).
- ✅ **Enable paranoid mode** (`api.paranoid = true`) to prevent account enumeration — unknown emails and wrong passwords return the same generic `invalid_authentication` error.
- ✅ **Rate limit the token endpoints.** The gem does not throttle `sign_in`/`sign_up`/`refresh`; put [rack-attack](https://github.com/rack/rack-attack) or an equivalent in front of them. Devise `lockable` only slows per-account brute force.
- ⚠️ **Audit `sign_up.extra_fields`.** Every listed field is mass-assignable at sign-up **and** echoed in every token/info response — never list privileged fields like `:role` or `:admin`.
- ✅ **Tokens are hashed at rest** (`api.hash_tokens`, default on): the database only holds SHA-256 digests, so a leaked backup or SQL log does not hand out live sessions. Raw tokens exist only in the issuing response. Token params are also filtered from request logs and `#inspect`.

The full threat-model review is in [docs/analysis/security-review.md](docs/analysis/security-review.md).

## Devise module compatibility

`devise-api` feature-detects the other modules on your model and adapts:

| Module | Behavior |
|---|---|
| `trackable` | `sign_in`/`sign_up` update the tracked fields (sign-in count, IPs, timestamps) |
| `lockable` | Failed sign-ins increment `failed_attempts`; lock state is reported in the error payload (unless paranoid/quiet); a successful sign-in resets the counter. Once locked, existing tokens stop working (`inactive_resource_owner`) and cannot be refreshed |
| `confirmable` | Sign-up of a user who is not yet active (unconfirmed, outside `allow_unconfirmed_access_for`) returns `201` with the resource owner and a `confirmable` notice but **no tokens**; they sign in once confirmed. Within `allow_unconfirmed_access_for`, sign-up returns tokens as usual |

Any other `active_for_authentication?` override on your model (e.g. a `suspended?` flag) is honored the same way. Set `api.require_active_resource_owner = false` to restore the pre-1.0 behavior.

## Customization

### Permit extra sign-up / sign-in attributes

Use Devise's standard parameter sanitizer — the token endpoints honor it:

```ruby
class ApplicationController < ActionController::API
  before_action :configure_permitted_parameters, if: :devise_controller?

  protected

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: %i[username first_name])
  end
end
```

Clients can send attributes flat (`{ "email": …, "username": … }`) or nested (`{ "user": { … } }`). `api.sign_up.extra_fields` also permits fields **and** echoes them in `resource_owner` responses.

### Shape the resource owner in responses

```ruby
api.resource_owner_serializer = lambda { |user, _request|
  { id: user.id, email: user.email, roles: user.roles.pluck(:name) }
}
```

Used for `resource_owner` in sign in / sign up / refresh responses and as the `info` body. The default renders `id`, `email`, `created_at`, `updated_at` plus `sign_up.extra_fields`.

For deeper changes (other keys, error bodies), prepend a decorator to `Devise::Api::Responses::TokenResponse` or `ErrorResponse` (`body`, `default_body`, `default_resource_owner`, `status`) from an initializer:

```ruby
# config/initializers/devise_api.rb
module TokenResponseWithServerTime
  def default_body
    super.merge(server_time: Time.current)
  end
end

Rails.application.config.to_prepare do
  Devise::Api::Responses::TokenResponse.prepend(TokenResponseWithServerTime)
end
```

### Swap the base classes

`base_token_model` and `base_controller` are stored as class *names* and resolved lazily, so you can subclass without load-order problems:

```ruby
# app/models/api_token.rb
class ApiToken < Devise::Api::Token
  belongs_to :organization, optional: true
end
```

```ruby
# config/initializers/devise.rb
Devise.setup do |config|
  config.api.configure do |api|
    api.base_token_model = 'ApiToken'
    api.base_controller = 'Api::BaseController'
  end
end
```

### Hook into the lifecycle

The `before_*` / `after_successful_*` callbacks (see [Configuration](#configuration)) are handy for audit logging, analytics, or sending welcome emails:

```ruby
api.after_successful_sign_up = lambda { |resource_owner, _token, _request|
  WelcomeMailer.with(user: resource_owner).welcome.deliver_later
}
```

`before_*` return values are ignored — raise, or use a `before_action` in a subclassed controller, if you need to halt a request.

### Gate token issuance (second factor, custom account state)

`api.authorize_token_issuance` runs right before a token is issued — after the password check on `sign_in`, on `refresh`, and on `sign_up`. Return `true` to issue, `false` to refuse with `token_issuance_denied` (401), or a Symbol to refuse with your own error code:

```ruby
api.authorize_token_issuance = lambda { |user, action, request|
  next true unless action == :sign_in && user.otp_required_for_login?

  otp = request.params[:otp_attempt]
  return :otp_required if otp.blank?

  user.validate_and_consume_otp!(otp) ? true : :invalid_otp
}
```

The client gets `{ "error": "otp_required", ... }` (401) and retries with `otp_attempt`. Add `devise.api.error_response.otp_required` to your locales for a custom description. A refused `sign_up` still creates the account but returns no tokens.

### Build your own services

Every endpoint delegates to a service object built on [dry-monads](https://dry-rb.org/gems/dry-monads), [dry-types](https://dry-rb.org/gems/dry-types), and [dry-initializer](https://dry-rb.org/gems/dry-initializer). Inherit from `Devise::Api::BaseService` to compose your own:

```ruby
# app/services/devise/api/tokens_service/v2/create.rb
module Devise::Api::TokensService::V2
  class Create < Devise::Api::BaseService
    option :params, type: Types::Hash, reader: true
    option :resource_class, type: Types::Class, reader: true

    def call
      # ...
      Success(resource)
    end
  end
end
```

```ruby
# app/controllers/api/v1/tokens_controller.rb
def create
  result = Devise::Api::TokensService::V2::Create.new(params: params, resource_class: Customer).call

  if result.success?
    render json: result.success, status: :created
  else
    render json: result.failure, status: 422
  end
end
```

Service contracts (inputs, success/failure values, composition) are documented in [docs/services.md](docs/services.md), and all supported customization points in [docs/extending.md](docs/extending.md).

## Documentation

Full documentation lives in [`docs/`](docs/README.md), organized as:

- **Tutorial:** [Getting started](docs/tutorials/getting-started.md) — from `rails new` to a tested, token-protected API.
- **How-to guides:** [Pundit/`current_user`](docs/how-to/devise-helpers-and-authorization.md), [SPA & mobile clients](docs/how-to/spa-and-mobile-clients.md), [several Devise models](docs/how-to/multiple-devise-models.md), [2FA](docs/how-to/two-factor-authentication.md), [OmniAuth](docs/how-to/omniauth.md), [GraphQL](docs/how-to/graphql.md), [Action Cable](docs/how-to/action-cable.md), [rate limiting](docs/how-to/rate-limiting.md), migrating from [devise_token_auth](docs/how-to/migrate-from-devise-token-auth.md) or [devise-jwt](docs/how-to/migrate-from-devise-jwt.md).
- **Reference:** [API & error catalog](docs/api-reference.md), [configuration](docs/configuration.md), [data model](docs/data-model.md), [services](docs/services.md), [extension points](docs/extending.md).
- **Explanation:** [architecture](docs/architecture.md), [security review](docs/analysis/security-review.md).

Using an AI coding assistant? Point it at [`llms.txt`](llms.txt) / [`llms-full.txt`](llms-full.txt) (the whole documentation in one file). Contributing with one? It should read [AGENTS.md](AGENTS.md).

## Development

```bash
bin/setup                # install dependencies
bundle exec rake         # what CI runs: RSpec + RuboCop
bundle exec rake rspec   # tests only
bin/console              # interactive prompt
```

Tests run against the dummy Rails app in `spec/dummy`. To install the gem locally run `bundle exec rake install`; to release, bump `version.rb` and run `bundle exec rake release`.

## Contributing

Bug reports and pull requests are welcome on [GitHub](https://github.com/nejdetkadir/devise-api) — see [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues privately ([SECURITY.md](SECURITY.md)). Please read [docs/README.md](docs/README.md) for the ground rules (docs are contractual — behavior changes must update the matching document) and check the [known-issues backlog](docs/analysis/known-issues.md) before "fixing" surprising code.

This project is intended to be a safe, welcoming space for collaboration; contributors are expected to follow the [code of conduct](CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](LICENSE).
