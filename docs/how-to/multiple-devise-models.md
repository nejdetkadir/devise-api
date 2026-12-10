# Several Devise models

Every model with `devise :api` gets its own endpoints from its `devise_for` line, and all models share the `devise_api_tokens` table (polymorphic `resource_owner`):

```ruby
# config/routes.rb
devise_for :users   # /users/tokens/*
devise_for :admins  # /admins/tokens/*
```

## Tokens stay in their scope

- The token endpoints enforce their scope: an `Admin` token is `invalid_token` on `/users/tokens/info`, `invalid_refresh_token` on `/users/tokens/refresh`, and ignored by `/users/tokens/revoke`.
- **Your** endpoints must say which model they accept — without a scope, `authenticate_devise_api_token!` accepts any `devise :api` model's token:

```ruby
class Admin::BaseController < ApplicationController
  before_action -> { authenticate_devise_api_token!(:admin) }   # a Devise scope or a model class
end
```

With `api.warden_strategy = true`, Devise's per-scope helpers do the same: `authenticate_admin!`, `current_admin`.

## Different behavior per model

Configuration is global (one `Devise.api.config`), but every proc receives the resource owner, so branch on its class:

```ruby
config.api.configure do |api|
  # Only admins with MFA set up may get tokens; users are unaffected
  api.authorize_token_issuance = ->(owner, _action, _request) { !owner.is_a?(Admin) || owner.mfa_enabled? }

  # Service accounts never expire, everyone else uses access_token.expires_in
  api.access_token.expires_in_infinite = ->(owner) { owner.is_a?(ServiceAccount) }

  api.after_successful_sign_in = ->(owner, _token, request) { AuditLog.sign_in!(owner, request.remote_ip) }
end
```

Lifetimes (`access_token.expires_in`, `refresh_token.expires_in`) are single values shared by all models; per-model session lifetimes are not supported in 1.0 (only `expires_in_infinite` can vary per owner). Personal access tokens take an explicit `expires_in` per token.

## Sign up

Sign up is available only for models that include Devise's `:registerable` module (and while `api.sign_up.enabled` is true). Leave `:registerable` off `Admin` and `/admins/tokens/sign_up` answers `sign_up_disabled`.
