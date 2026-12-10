# devise-api documentation

Organized by what you need right now ([Diátaxis](https://diataxis.fr)). Everything here is kept in sync with the code — a change in behavior updates the matching page in the same pull request.

## Tutorial — learn by building

- [Getting started](tutorials/getting-started.md): a Rails API with sign up, sign in, refresh, a protected endpoint and request specs, from `rails new` to `curl`.

## How-to guides — solve a specific problem

| Guide | When |
|---|---|
| [Use `current_user` with Pundit, PaperTrail & co.](how-to/devise-helpers-and-authorization.md) | Your code (or a gem) expects `authenticate_user!` / `current_user` |
| [Build an SPA or mobile client](how-to/spa-and-mobile-clients.md) | Storing tokens, refreshing with rotation, handling 401s |
| [Several Devise models](how-to/multiple-devise-models.md) | `User` and `Admin` both use `devise :api` |
| [Two-factor authentication](how-to/two-factor-authentication.md) | Require an OTP before issuing tokens |
| [Sign in with OmniAuth (Google, GitHub, …)](how-to/omniauth.md) | Exchange a provider login for devise-api tokens |
| [GraphQL](how-to/graphql.md) | Pass the authenticated user into graphql-ruby's context |
| [Action Cable](how-to/action-cable.md) | Authenticate WebSocket connections with a token |
| [Rate limiting](how-to/rate-limiting.md) | Throttle sign in / sign up / refresh |
| [Migrate from devise_token_auth](how-to/migrate-from-devise-token-auth.md) | Replacing `mount_devise_token_auth_for` |
| [Migrate from devise-jwt](how-to/migrate-from-devise-jwt.md) | Moving from JWTs to revocable opaque tokens with refresh |
| [Upgrade from 0.x to 1.0](../UPGRADING.md) | Existing installations |

## Reference — look things up

| Document | Contents |
|---|---|
| [api-reference.md](api-reference.md) | Every endpoint, request/response payload, and the full error catalog with HTTP statuses |
| [configuration.md](configuration.md) | Every `Devise.api.config` setting: default, type, and the code that consumes it |
| [data-model.md](data-model.md) | `devise_api_tokens` schema, hashing at rest, token lifecycle, refresh chains, personal tokens, pruning |
| [services.md](services.md) | Service-object contracts (inputs, `Success`/`Failure` values, composition) |
| [extending.md](extending.md) | Supported customization points |

## Explanation — understand the design

| Document | Contents |
|---|---|
| [architecture.md](architecture.md) | Components, boot sequence, request lifecycle (diagrams) and the invariants behind them |
| [analysis/security-review.md](analysis/security-review.md) | Threat model and the security findings (SEC-*), resolved and open |

## Contributing

| Document | Contents |
|---|---|
| [../AGENTS.md](../AGENTS.md) | Rules and repository map for coding agents and contributors — start here |
| [development.md](development.md) | Setup, commands, CI matrix, packaging, release process |
| [testing.md](testing.md) | Test layout, dummy app, helpers, coverage map |
| [roadmap.md](roadmap.md) | The agreed 1.0 plan with the evidence behind it |
| [analysis/known-issues.md](analysis/known-issues.md) | Code-quality backlog (KI-*) |

Machine-readable entry points for LLM tools: [`llms.txt`](../llms.txt) (index) and [`llms-full.txt`](../llms-full.txt) (README + every doc in one file, regenerated with `ruby script/llms_full.rb > llms-full.txt`).
