# Build an SPA or mobile client

The contract a client needs:

| Step | Request | Keep from the response |
|---|---|---|
| Sign up / sign in | `POST /users/tokens/sign_up` or `/sign_in` with JSON credentials | `token`, `refresh_token`, `expires_in` |
| Call the API | `Authorization: Bearer <token>` | — |
| Access token expired (`401 expired_token`) | `POST /users/tokens/refresh` with `Authorization: Bearer <refresh_token>` | **both** new `token` and new `refresh_token` |
| Sign out | `POST /users/tokens/revoke` with `Authorization: Bearer <token>` | — |

## Refresh exactly once at a time

Refresh-token rotation is on by default: each refresh revokes the refresh token you sent, and **sending a revoked refresh token again revokes the whole session** (reuse detection). A client that fires several requests at once, sees several `401 expired_token` responses and refreshes for each of them would trip that detection and sign itself out. Funnel refreshes through a single in-flight promise:

```js
let refreshing = null

async function refreshTokens() {
  refreshing ??= fetch('/users/tokens/refresh', {
    method: 'POST',
    headers: { Authorization: `Bearer ${store.refreshToken}` },
  })
    .then(async (res) => {
      if (!res.ok) throw new Error('session ended')
      const body = await res.json()
      store.save({ token: body.token, refreshToken: body.refresh_token })
    })
    .finally(() => { refreshing = null })
  return refreshing
}

export async function api(path, options = {}) {
  const send = () => fetch(path, { ...options, headers: { ...options.headers, Authorization: `Bearer ${store.token}` } })
  let res = await send()
  if (res.status === 401 && (await res.clone().json()).error === 'expired_token') {
    await refreshTokens()
    res = await send()
  }
  return res
}
```

Treat these as "signed out, show the login screen": `revoked_token` or `expired_refresh_token` from `/refresh`, `invalid_token`, and `inactive_resource_owner` (the account was locked or is not confirmed).

## Where to store tokens

- **Mobile:** the platform's secure storage (iOS Keychain, Android Keystore-backed storage). Never plain `SharedPreferences`/`UserDefaults`.
- **SPA:** devise-api returns tokens in the JSON body; it does not set cookies. Keep the access token in memory. Persisting the refresh token (e.g. `localStorage`) survives reloads but is readable by any script running on your origin, so it requires a strict Content Security Policy and no third-party scripts you do not trust. If that trade-off is not acceptable, put a thin backend-for-frontend in front of the API that holds the refresh token in an `HttpOnly; Secure; SameSite` cookie.

## Errors are machine-readable

Every error body has a stable `error` symbol plus translated `error_description` messages — switch on `error`, show `error_description`. The full catalog with HTTP statuses: [api-reference.md](../api-reference.md#error-catalog).

## CORS

Browsers calling the API from another origin need CORS (e.g. the `rack-cors` gem) allowing the `Authorization` header:

```ruby
# config/initializers/cors.rb
Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins 'https://app.example.com'
    resource '*', headers: :any, methods: %i[get post put patch delete options]
  end
end
```
