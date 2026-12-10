# Rate limiting

devise-api does not throttle anything. Devise's `:lockable` slows guessing per account, but not credential stuffing across many accounts, sign-up spam, or refresh abuse. Put limits on the token endpoints.

## Rails' built-in `rate_limit` (Rails >= 7.2)

Subclass the token controller and route your scope to it:

```ruby
# app/controllers/users/tokens_controller.rb
class Users::TokensController < Devise::Api::TokensController
  rate_limit to: 10, within: 3.minutes, only: :sign_in
  rate_limit to: 5, within: 1.hour, only: :sign_up
  rate_limit to: 30, within: 1.minute, only: :refresh
end
```

```ruby
# config/routes.rb
devise_for :users, controllers: { tokens: 'users/tokens' }
```

`rate_limit` counts per IP by default (`by:` changes that) and stores counters in `Rails.cache` (or `store:`) — use a cache shared by all app servers (Redis, Solid Cache), not the default memory store. Exceeding the limit answers `429 Too Many Requests`.

## rack-attack (any Rails version)

```ruby
# Gemfile
gem 'rack-attack'

# config/initializers/rack_attack.rb
class Rack::Attack
  token_endpoint = ->(req, action) { req.post? && req.path.end_with?("/tokens/#{action}") }

  throttle('tokens/sign_in/ip', limit: 10, period: 3.minutes) { |req| req.ip if token_endpoint.(req, 'sign_in') }
  throttle('tokens/sign_up/ip', limit: 5, period: 1.hour) { |req| req.ip if token_endpoint.(req, 'sign_up') }
  throttle('tokens/refresh/ip', limit: 30, period: 1.minute) { |req| req.ip if token_endpoint.(req, 'refresh') }
end
```

Make sure `Rack::Attack.cache.store` is shared across servers, and that `req.ip` is the client IP behind your load balancer (`config.action_dispatch.trusted_proxies`).

With the opt-in [JSON password reset](../api-reference.md#opt-in-account-endpoints), also limit `POST /<scope>/tokens/password_reset` and `/confirmation` — they send emails.
