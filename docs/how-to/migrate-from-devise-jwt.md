# Migrate from devise-jwt

[devise-jwt](https://github.com/waiting-for-dev/devise-jwt) issues self-contained JWTs from Devise's sessions controller and checks a revocation strategy on every request. devise-api issues opaque tokens backed by a table and adds refresh tokens. Typical reasons to move: you need refresh tokens, per-session revocation, or simpler sign-out semantics.

## Concepts

| devise-jwt | devise-api |
|---|---|
| `devise :jwt_authenticatable, jwt_revocation_strategy: ...` | `devise :api` |
| Token in the `Authorization` **response header** of `POST /users/sign_in` | Token pair in the JSON **body** of `POST /users/tokens/sign_in` |
| `config.jwt { expiration_time ... }`, secret key | `api.access_token.expires_in` / `api.refresh_token.expires_in`; no signing secret |
| Revocation strategies (`JTIMatcher`, `Denylist`, `Allowlist`) | Every token is a row: `POST /users/tokens/revoke` revokes it, `revoke!`/`revoke_family!` server-side |
| No refresh token (renew by signing in again) | `POST /users/tokens/refresh` with rotation and reuse detection |
| Warden strategy: `authenticate_user!` / `current_user` | `api.warden_strategy = true` for the same helpers, or `authenticate_devise_api_token!` |
| Sign out via `DELETE /users/sign_out` (revocation request) | `POST /users/tokens/revoke` |

## Steps

1. Add devise-api and its table:
   ```bash
   bundle add devise-api
   bin/rails generate devise_api:install && bin/rails db:migrate
   ```
2. On the model, replace `:jwt_authenticatable, jwt_revocation_strategy: ...` with `:api`.
3. Set `api.warden_strategy = true` so existing `before_action :authenticate_user!` keeps working.
4. Update clients: sign in at `/users/tokens/sign_in`, read `token` / `refresh_token` from the body, refresh on `401 expired_token`, sign out with `/users/tokens/revoke` ([SPA and mobile clients](spa-and-mobile-clients.md)).
5. Remove devise-jwt, its `config.jwt` block and secret, and the revocation storage (denylist table or `jti` column) once no JWTs are in use.

Issued JWTs are not recognized by devise-api, so clients sign in once after the switch; ship the client change with the API change.
