# AGENTS.md

Operating manual for AI coding agents (and humans) working **on** this repository. Building an app **with** devise-api? Read [README.md](README.md) and [docs/README.md](docs/README.md) instead.

## What this is

`devise-api` is a Rails engine gem: token-based API authentication for Devise. A model opts in with `devise :api`; `devise_for` then draws `/<scope>/tokens/{sign_up,sign_in,refresh,revoke,info}` (plus opt-in `password_reset` / `confirmation`). Tokens are opaque, stored as SHA-256 digests in `devise_api_tokens`, with refresh-token rotation and reuse detection. Supports Ruby >= 3.1, Rails >= 7.0, Devise >= 4.8.

## Commands

```bash
bundle install
bundle exec rake                 # rspec (95% coverage gate; the suite sits at 100% line + branch) + rubocop — what CI runs
bundle exec rspec spec/requests/tokens_spec.rb:95      # one example
bundle exec rubocop -a           # safe autocorrect (single quotes, 120-char lines, target Ruby 3.1)
BUNDLE_GEMFILE=gemfiles/rails_7_0.gemfile bundle install && BUNDLE_GEMFILE=gemfiles/rails_7_0.gemfile bundle exec rake rspec
ruby script/llms_full.rb > llms-full.txt   # regenerate after changing README/docs (a spec fails when it is stale)
```

## Rules

1. **Finish on green:** `bundle exec rake` passes, coverage stays at 100%, no new `rubocop:disable`.
2. **Behavior changes come with request specs** (`spec/requests/`) and, for services, monad-contract specs (`spec/services/`).
3. **Docs are contractual.** Update the matching file in `docs/` (and README when user-facing), add a `CHANGELOG.md` entry under *Unreleased*, and an `UPGRADING.md` item for anything breaking. Then regenerate `llms-full.txt`.
4. **Public API is broad:** error symbols (`ErrorResponse::ERROR_TYPES`), response keys, HTTP statuses, config keys, helper/method names. Adding an error type = `ERROR_TYPES` + status mapping + `config/locales/en.yml` (`devise.api.error_response.*`) + `docs/api-reference.md`.
5. **Never reference `Devise::Api::Token` or the controller base class directly in library code** — go through `Devise.api.config.base_token_model.constantize` / `base_controller`.
6. **Nothing in `lib/` may load an Active Record model at require time** (it would load `ActiveRecord::Base` before host initializers; `spec/devise/api/boot_spec.rb` guards this). Models live in `app/models`.
7. **Look tokens up by digest:** `find_by_access_token(raw)` / `find_by_refresh_token(raw)`, never `find_by(access_token: raw)`. Raw values exist only right after issuance (`plaintext_*`).
8. **Schema changes touch four places:** install template (`lib/devise/api/generators/templates/migration.rb.erb`), an upgrade migration template (`.../templates/upgrade/` + `UpgradeGenerator`), the dummy app (`spec/dummy/db/migrate` + `schema.rb`), and `docs/data-model.md` + `UPGRADING.md`.
9. **Check `docs/analysis/known-issues.md` and `security-review.md`** before "fixing" surprising code; update them when you resolve an item. The plan of record is `docs/roadmap.md`.
10. Keep classes under the RuboCop length limits by extracting concerns (see `TokenSecrets`, `TokenPruning`, `TokenParams`), not by disabling cops.

## Map

| Concern | Where |
|---|---|
| Entry point, Devise module registration, `create_devise_api_token!` | `lib/devise/api.rb` |
| Settings (`Devise.api.config`, dry-configurable) | `lib/devise/api/configuration.rb` → `docs/configuration.md` |
| Routes (`Mapper#devise_api`) | `lib/devise/api/rails/routes.rb` |
| Token endpoints | `app/controllers/devise/api/tokens_controller.rb` (+ concerns `TokenParams`, `RendersResponses`) |
| Password reset / confirmation endpoints | `app/controllers/devise/api/{passwords,confirmations}_controller.rb` |
| Services (dry-monads, `Devise::Api::Types`) | `app/services/devise/api/**` → `docs/services.md` |
| Token model, hashing, pruning, personal tokens | `app/models/devise/api/{token,token_secrets,token_pruning,personal_tokens}.rb` → `docs/data-model.md` |
| Token extraction + validation (helpers & Warden) | `lib/devise/api/token_authentication.rb`, `controllers/helpers.rb`, `strategies/token.rb` |
| Responses + error catalog | `lib/devise/api/responses/*` → `docs/api-reference.md` |
| Generators (`devise_api:install`, `devise_api:upgrade`) | `lib/devise/api/generators/` |
| Test helpers for host apps | `lib/devise/api/test_helpers.rb` |
| Dummy host app used by the suite | `spec/dummy` (User: confirmable/lockable/trackable; AdminUser: bare) |

Architecture and request lifecycle: [docs/architecture.md](docs/architecture.md). Test layout and conventions: [docs/testing.md](docs/testing.md).

## Workflow conventions

- Branch names `feature/…`, `fix/…`, `docs/…`, `chore/…`; conventional commits (`feat:`, `fix:`, `docs:`, `chore(ci):`, `!` for breaking).
- Releases are a maintainer decision (version bump, tag, RubyGems publish) — do not release from an agent session.
