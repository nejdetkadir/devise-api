# Sign in with OmniAuth (Google, GitHub, …)

OmniAuth runs a browser redirect flow; devise-api only needs to mint tokens at the end of it. Set up the provider with Devise's `:omniauthable` module as described in [Devise's OmniAuth guide](https://github.com/heartcombo/devise/wiki/OmniAuth:-Overview), then issue tokens in the callback.

```ruby
# app/controllers/users/omniauth_callbacks_controller.rb
class Users::OmniauthCallbacksController < Devise::OmniauthCallbacksController
  def google_oauth2
    user = User.from_omniauth(request.env['omniauth.auth']) # your find-or-create logic
    return redirect_to("#{frontend_url}/login#error=account", allow_other_host: true) unless user.persisted?

    token = user.create_devise_api_token!
    # The fragment (#...) never reaches servers or logs; the SPA reads it and clears the URL
    redirect_to "#{frontend_url}/auth/callback#access_token=#{token.plaintext_access_token}" \
                "&refresh_token=#{token.plaintext_refresh_token}&expires_in=#{token.expires_in}",
                allow_other_host: true
  end

  private

  def frontend_url = ENV.fetch('FRONTEND_URL')
end
```

```ruby
# config/routes.rb
devise_for :users, controllers: { omniauth_callbacks: 'users/omniauth_callbacks' }
```

Things to know:

- **API-only apps need a session for the OmniAuth dance** (OmniAuth stores its `state` there). Add the cookie and session middleware back, e.g. `config.middleware.use ActionDispatch::Cookies` and `config.middleware.use ActionDispatch::Session::CookieStore` in `config/application.rb`. devise-api's own endpoints do not use the session.
- OmniAuth 2 requires the request phase to be a `POST` with CSRF protection (`omniauth-rails_csrf_protection`).
- `create_devise_api_token!` is trusted server-side issuance: it skips `authorize_token_issuance` and the active-owner check, so check `user.active_for_authentication?` (and any second factor) yourself before calling it.
- Native mobile apps usually get an ID token from the provider SDK instead of a browser redirect; verify that ID token server-side in your own endpoint and call `create_devise_api_token!` there.
