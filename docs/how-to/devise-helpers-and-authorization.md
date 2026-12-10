# Use `current_user` with Pundit, PaperTrail & co.

Many gems (and most Rails code) expect Devise's `authenticate_user!` and `current_user`. devise-api gives you two ways to provide them.

## Option A — the Warden strategy (recommended)

```ruby
# config/initializers/devise.rb
config.api.configure do |api|
  api.warden_strategy = true
end
```

Devise's helpers for every `devise :api` scope now accept access tokens:

```ruby
class ApplicationController < ActionController::API
  before_action :authenticate_user!
end

class OrdersController < ApplicationController
  def index
    render json: current_user.orders
  end
end
```

- **Pundit** calls `pundit_user`, which defaults to `current_user` — nothing else to do.
- **PaperTrail**'s `user_for_paper_trail` uses `current_user` when it is defined — nothing else to do.
- `user_signed_in?`, `authenticate_admin!`, etc. work per scope.

The strategy never writes to the session, does not count requests as trackable sign-ins, and applies the same checks as `authenticate_devise_api_token!` (scope, expiry, revocation, active owner). Failures are rendered by Devise's failure app: `401 {"error": "Token has expired"}` (the message is devise-api's, the shape is Devise's). Browser sessions keep working side by side: a request without a token falls through to Devise's usual strategies.

## Option B — keep the devise-api helpers and bridge them

If you prefer devise-api's error payloads (`{"error": "expired_token", "error_description": [...]}`), keep `authenticate_devise_api_token!` and point the gems at `current_devise_api_user`:

```ruby
class ApplicationController < ActionController::API
  before_action :authenticate_devise_api_token!

  private

  def pundit_user = current_devise_api_user          # Pundit
  def user_for_paper_trail = current_devise_api_user&.id # PaperTrail
end
```

Avoid overriding `current_user` itself in apps that also have browser sessions — Option A handles both.

## Restricting endpoints to session tokens

Personal access tokens authenticate like any access token. For actions that must only accept an interactive session (e.g. changing the password), check the token kind:

```ruby
before_action -> { head :forbidden if current_devise_api_token&.personal? }, only: :update_password
```
