# Migrate from devise_token_auth

What changes for your clients and your code when you replace [devise_token_auth](https://github.com/lynndylanhurley/devise_token_auth) with devise-api.

## Concepts

| devise_token_auth | devise-api |
|---|---|
| `mount_devise_token_auth_for 'User', at: 'auth'` | `devise_for :users` + `devise :api` on the model |
| Headers `access-token`, `client`, `uid`, `expiry`, `token-type` | One header: `Authorization: Bearer <token>` |
| Token changes on every request (optional `change_headers_on_each_request`), batch-request window | Token is stable for its lifetime; a separate refresh token renews it (with rotation + reuse detection) |
| Tokens in a JSON `tokens` column on `users` (one entry per client/device) | One row per session in `devise_api_tokens`, stored as SHA-256 digests |
| `POST /auth` (sign up), `POST /auth/sign_in`, `DELETE /auth/sign_out`, `GET /auth/validate_token` | `POST /users/tokens/sign_up`, `POST /users/tokens/sign_in`, `POST /users/tokens/revoke`, `GET /users/tokens/info` |
| — | `POST /users/tokens/refresh` |
| `POST /auth/password` (send reset email) | `POST /users/tokens/password_reset` (opt-in: `api.password_reset.enabled`) |
| `GET /auth/password/edit` redirect + `PUT /auth/password` | `PUT /users/tokens/password_reset` with `reset_password_token`, `password`, `password_confirmation` in the body |
| `POST /auth/confirmation` (resend) / confirmation link | `POST` / `PUT /users/tokens/confirmation` (opt-in: `api.confirmation.enabled`) |
| `include DeviseTokenAuth::Concerns::SetUserByToken` + `authenticate_user!` | `api.warden_strategy = true` + `authenticate_user!` / `current_user`, or `authenticate_devise_api_token!` / `current_devise_api_user` |

## Steps

1. Add devise-api, generate its table and add `:api` to the model:
   ```bash
   bundle add devise-api
   bin/rails generate devise_api:install && bin/rails db:migrate
   ```
2. Replace `include DeviseTokenAuth::Concerns::User` with `:api` in the `devise` call, and remove `DeviseTokenAuth::Concerns::SetUserByToken` from your controllers.
3. Replace `mount_devise_token_auth_for` with `devise_for :users` in `config/routes.rb` (keep your other Devise route options).
4. Keep `authenticate_user!` / `current_user` by setting `api.warden_strategy = true` (see [Devise helpers and authorization](devise-helpers-and-authorization.md)).
5. Permit extra sign-up attributes with `devise_parameter_sanitizer.permit(:sign_up, keys: [...])`, as before — devise-api honors it.
6. Update clients: send `Authorization: Bearer`, store the `token` and `refresh_token` from the JSON body instead of reading response headers, and refresh on `401 expired_token` ([SPA and mobile clients](spa-and-mobile-clients.md)). Note that request bodies are flat (`{ "email": …, "password": … }`) or nested under the scope (`{ "user": { … } }`).
7. Remove devise_token_auth and, once nothing reads them, its columns (`tokens`, and `provider`/`uid` unless you use them for OmniAuth).

Existing devise_token_auth tokens cannot be converted (they are stored hashed), so every client signs in once after the switch. Ship the client update first or alongside the API change.
