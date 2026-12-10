# Architecture

`devise-api` is a Rails engine gem that adds opaque-token API authentication (access + refresh tokens) on top of [Devise](https://github.com/heartcombo/devise). It plugs into Devise's own extension mechanism: it registers an `:api` module via `Devise.add_module`, so host models opt in with `devise :api` and routes appear automatically through `devise_for`.

## Core invariants

These two decisions shape every file in the gem:

1. **One global configuration object.** `Devise.api` (installed in `lib/devise/api.rb` as a `mattr_accessor` holding a `Devise::Api::Configuration` instance) is the single source of truth. Every tunable — token TTLs, generators, callbacks, header names, base classes — is read at *use time* from `Devise.api.config.*`. There is no per-model configuration.
2. **Base classes are strings, resolved lazily.** `base_token_model` (default `'Devise::Api::Token'`) and `base_controller` (default `'::DeviseController'`) are stored as class *names* and `constantize`d at each use site. This lets host apps substitute subclasses without load-order problems. **Library code must never reference `Devise::Api::Token` directly** — always go through `Devise.api.config.base_token_model.constantize`.

## Component map

```mermaid
graph TD
    subgraph "Host Rails app"
        RM["Model with `devise :api`"]
        RT["routes.rb — devise_for :users"]
        INIT["initializer — Devise.setup { config.api.configure }"]
    end

    subgraph "Routing layer"
        MAP["ActionDispatch::Routing::Mapper#devise_api<br/>lib/devise/api/rails/routes.rb"]
    end

    subgraph "Controller layer"
        TC["Devise::Api::TokensController<br/>app/controllers/devise/api/tokens_controller.rb"]
        HLP["Controllers::Helpers (mixed into ALL ActionController)<br/>lib/devise/api/controllers/helpers.rb"]
    end

    subgraph "Service layer (dry-monads)"
        SI["ResourceOwnerService::SignIn"]
        SU["ResourceOwnerService::SignUp"]
        AU["ResourceOwnerService::Authenticate"]
        CR["TokensService::Create"]
        RF["TokensService::Refresh"]
        RV["TokensService::Revoke"]
    end

    subgraph "Response layer"
        TR["Responses::TokenResponse"]
        ER["Responses::ErrorResponse"]
    end

    subgraph "Persistence"
        TK["Devise::Api::Token (AR model)<br/>devise_api_tokens table"]
    end

    CFG[("Devise.api.config<br/>Dry::Configurable")]

    RT --> MAP --> TC
    TC --> SI & SU & RF & RV
    SI --> AU
    SI --> CR
    SU --> CR
    RF --> CR
    TC --> TR & ER
    HLP --> TK
    TC --> HLP
    CR & RV --> TK
    RM -- "has_many :access_tokens" --> TK
    INIT -.configures.-> CFG
    CFG -.read at use time by.-> TC & TK & HLP & TR & ER & CR
```

## Boot / integration sequence

What happens when a host app uses the gem — the "magic" is concentrated in `lib/devise/api.rb`:

1. `require 'devise/api'` (via Bundler) loads configuration, responses, helpers, and generator.
2. `Devise.api = Devise::Api::Configuration.new` installs the global config.
3. `Devise::Models::Api` is defined: an `ActiveSupport::Concern` that adds `has_many :access_tokens` (polymorphic `resource_owner`, `dependent: :destroy`) and the class method `supported_devise_modules` (a `devise_modules.inquiry` used throughout to feature-detect `trackable?` / `lockable?` / `confirmable?`).
4. `Devise.add_module :api, strategy: :devise_api_token, no_input: true, controller: :tokens, route: { api: %i[revoke refresh sign_up sign_in info] }` registers the module with Devise. The `:devise_api_token` Warden strategy (`lib/devise/api/strategies/token.rb`) is therefore part of every `:api` scope's default strategies, but it is **inert unless `api.warden_strategy` is enabled** (`valid?` is false). By default, API requests are authenticated only by the controller helpers. Both paths share `Devise::Api::TokenAuthentication` (extraction + scope/expiry/revocation/active checks).
5. `ActiveSupport.on_load(:action_controller)` includes `Devise::Api::Controllers::Helpers` into **every** controller, so `authenticate_devise_api_token!`, `current_devise_api_token`, and `current_devise_api_user` are available anywhere.
6. `Devise::Api::Rails::Engine` (an isolated engine) makes `app/controllers`, `app/models` and `app/services` autoloadable. Nothing in `lib/` references an Active Record model at require time: the gem is required during `Bundler.require`, before the host app's initializers, and loading `ActiveRecord::Base` that early would make Rails drop the `config.active_record.*` settings those initializers set (and would capture `base_token_model` before the host configures it). `spec/devise/api/boot_spec.rb` guards this.
7. `lib/devise/api/rails/routes.rb` reopens `ActionDispatch::Routing::Mapper` to define `#devise_api`, which Devise's `devise_for` dispatches to (because of the `route:` key in step 4). It draws, under `/<scope>/tokens` (path segment and controller both overridable):
   - `POST sign_up`, `POST sign_in`, `POST refresh`, `POST revoke`, `GET info`
   - opt-in, per Devise module: `POST/PUT password_reset` (`:recoverable`, `password_reset.enabled`) and `POST/PUT confirmation` (`:confirmable`, `confirmation.enabled`) → `Devise::Api::PasswordsController` / `ConfirmationsController`. All controllers share `Devise::Api::TokenParams` and `Devise::Api::RendersResponses` (`app/controllers/concerns/devise/api/`).

## Request lifecycle

Every `TokensController` action follows the same template — **callback → service → response**:

```mermaid
sequenceDiagram
    participant C as Client
    participant TC as TokensController
    participant CB as Config callbacks
    participant S as Service (dry-monads)
    participant R as TokenResponse / ErrorResponse

    C->>TC: POST /users/tokens/sign_in
    TC->>CB: before_sign_in.call(params, request, resource_class)
    TC->>S: ResourceOwnerService::SignIn.new(params:, resource_class:).call
    alt Success(token)
        S-->>TC: Success(Devise::Api::Token)
        TC->>TC: call_devise_trackable! (if trackable)
        TC->>R: TokenResponse.new(request, token:, action: :sign_in)
        TC->>CB: after_successful_sign_in.call(owner, token, request)
        TC-->>C: 200 { token, refresh_token, expires_in, token_type, resource_owner }
    else Failure(hash)
        S-->>TC: Failure(error: :invalid_authentication, record: user)
        TC->>R: ErrorResponse.new(request, resource_class:, **failure)
        TC-->>C: 401/400/422 { error, error_description, lockable?, confirmable? }
    end
```

Key details:

- The controller inherits from `Devise.api.config.base_controller.constantize` (default `::DeviseController`), so Devise's `resource_class` (derived from the route scope, e.g. `devise_for :users` → `User`) is available for free. CSRF verification is skipped; `wrap_parameters false`.
- Services return `Success(token)` or `Failure(hash)` where the hash is `{ error: <symbol>, record: <model or nil> }` — splatted directly into `ErrorResponse.new`. The error symbol must exist in `ErrorResponse::ERROR_TYPES` and have a locale entry.
- Only `info` runs `authenticate_devise_api_token!`. `revoke` and `refresh` look up the token themselves and respond based on what they find (`revoke` with an unknown token still returns `204`).
- `refresh` looks tokens up **by `refresh_token` column**, everything else by `access_token` column — same extraction logic (`find_devise_api_token`), different lookup.

Strong parameters live in `Devise::Api::TokenParams` (`app/controllers/concerns/devise/api/token_params.rb`): flat params are nested under the scope, then sanitized with `devise_parameter_sanitizer` (plus `sign_up.extra_fields`).

## Token extraction

`Controllers::Helpers#find_devise_api_token` honors `Devise.api.config.authorization.location`:

- `:header` (default) — `request.headers['Authorization']`, stripping the `'Bearer '` scheme prefix (both header name and scheme configurable)
- `:params` — `params['access_token']` (key configurable)
- `:both` — params first, then header

## Directory layout (engine-loaded vs require-loaded)

```
app/                                  # autoloaded via the engine
  controllers/devise/api/tokens_controller.rb
  models/devise/api/token.rb          # ActiveRecord model — autoloaded, never required from lib/ (see below)
  services/devise/api/                # BaseService + 2 service namespaces
lib/devise/api.rb                     # entry point: module registration, global config
lib/devise/api/
  configuration.rb                    # Dry::Configurable settings tree
  controllers/helpers.rb              # mixed into ActionController
  responses/{token,error}_response.rb # plain Ruby response builders
  rails/{engine,routes}.rb
  generators/install_generator.rb     # rails g devise_api:install
  generators/templates/migration.rb.erb
config/locales/en.yml                 # all user-facing strings (devise.api.error_response.*)
spec/dummy/                           # Rails host app used by the test suite (boots on every supported Rails)
```

## Dependency notes

- **dry-rb stack** (`dry-configurable`, `dry-initializer`, `dry-monads`, `dry-types`): configuration + service objects. The dry-types module is `Devise::Api::Types` (`lib/devise/api/types.rb`, `include Dry.Types()`); `BaseService::Types` aliases it so subclasses — including host-app services in other namespaces — can write `Types::Hash`. The gem defines no top-level `::Types` constant.
- **devise** `>= 4.8` (4.8.0 added `Lockable#reset_failed_attempts!`, which `SignIn` calls): model registration, `find_for_authentication`, `valid_password?`, `friendly_token`, lockable/confirmable/trackable integration.
- **railties / actionpack / activerecord** `>= 7.0`, Ruby `>= 3.1` — the whole range is exercised in CI (see [testing.md](testing.md)).
