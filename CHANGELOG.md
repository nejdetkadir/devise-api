# Changelog

## [Unreleased]

## [1.0.0] - 2026-12-21

Upgrading from 0.x? Follow [UPGRADING.md](UPGRADING.md): this release has breaking changes and needs migrations.

### Added
- Opt-in JSON endpoints for `:recoverable` and `:confirmable` models (`api.password_reset.enabled`, `api.confirmation.enabled`): `POST/PUT /<scope>/tokens/password_reset` and `POST/PUT /<scope>/tokens/confirmation`. A successful reset revokes the owner's session tokens and returns a new pair when Devise's `sign_in_after_reset_password` is on (addresses #35, #37)
- Personal access tokens: `user.create_devise_api_personal_token!(name:, expires_in: nil)` issues named, non-refreshable tokens that optionally never expire, tracked with `last_used_at`, listed via `access_tokens.personal` and revoked with `revoke!`. Existing installs: `rails g devise_api:upgrade` adds the columns (addresses #50)
- Opt-in Warden strategy (`api.warden_strategy = true`): Devise's `authenticate_user!`, `current_user` and `user_signed_in?` accept access tokens (no session writes, no trackable sign-in per request, same scope/expiry/revocation/active checks)
- `Devise::Api::Token.prune!` and `rake devise_api:tokens:prune` delete token rows whose access and refresh tokens have both expired (previously nothing ever removed them)
- `api.resource_owner_serializer` — shape the `resource_owner` object (and the `info` body) with a proc instead of prepending a response decorator
- `user.create_devise_api_token!` — issue a token pair from server-side code (seeds, OmniAuth callbacks, tests); returns the token with its raw values
- `Devise::Api::TestHelpers#devise_api_auth_headers` (`require 'devise/api/test_helpers'`) for host-app request/integration tests (RSpec and Minitest)
- `sign_up` / `sign_in` honor Devise's parameter sanitizer: `devise_parameter_sanitizer.permit(:sign_up, keys: [...])` (and custom sanitizer classes) now work without subclassing the controller, and credentials may also be nested under the scope (`{ "user": { … } }`). Addresses #10, #32, #52
- `api.authorize_token_issuance` — a hook that can veto token issuance on sign in (after the password check), refresh and sign up, e.g. for a second factor. Return `true`, `false` (→ `token_issuance_denied`, 401) or your own error Symbol (401, translated via `devise.api.error_response.<symbol>` when defined). `SignIn`/`SignUp`/`Refresh` services accept an optional `request:`; `ErrorResponse.new` accepts `status:`

### Documentation
- `CONTRIBUTING.md`, `SECURITY.md` (private vulnerability reporting), issue and pull request templates
- Documentation restructured into a tutorial, how-to guides (Pundit/`current_user`, SPA & mobile clients, several Devise models, 2FA, OmniAuth, GraphQL, Action Cable, rate limiting, migrating from devise_token_auth and devise-jwt), reference and explanation pages
- `AGENTS.md` for coding agents (`CLAUDE.md` imports it), `llms.txt` and a generated `llms-full.txt`, with CI checks for stale generated docs and broken links

### Security
- **Breaking:** `sign_up` requires the model's `:registerable` Devise module; models without it (e.g. an `Admin`) answer `sign_up_disabled` instead of creating an account
- **Breaking:** secure defaults — `authorization.location` defaults to `:header` (was `:both`; params-based tokens leak into logs) and `refresh_token.rotation_enabled` defaults to `true` (was `false`). Set them back explicitly if you need the old behavior
- **Breaking:** tokens are stored as SHA-256 digests (`api.hash_tokens`, default `true`); raw tokens are only returned at issuance. `Token#access_token`/`#refresh_token` now return digests — use `#plaintext_access_token`/`#plaintext_refresh_token` right after issuance and `Token.find_by_access_token(raw)`/`.find_by_refresh_token(raw)` for lookups. Existing installs: `rails g devise_api:upgrade` generates a migration that digests stored rows in place (sessions survive). See UPGRADING.md
- **Breaking:** tokens of resource owners that are not `active_for_authentication?` (locked, unconfirmed outside `allow_unconfirmed_access_for`, or any host override) are now rejected with the new `inactive_resource_owner` error (401) and can no longer be refreshed. Sign-up of a not-yet-active owner returns `201` with the resource owner and `confirmable` notice but no tokens. Opt out with `api.require_active_resource_owner = false`
- **Breaking:** the `/<scope>/tokens/*` endpoints only accept tokens of their own Devise scope (an `AdminUser` token is rejected on `/users/tokens/info` and `/users/tokens/refresh`, and ignored by `/users/tokens/revoke`). `authenticate_devise_api_token!` accepts an optional scope (`:user` or a model class) to do the same on your endpoints

### Changed
- **Breaking:** the misspelled `failed_attemps` key was removed from lockable error payloads (use `failed_attempts`)
- Refresh-token lifetime is snapshotted per row (`refresh_token_expires_in` column), so changing `refresh_token.expires_in` no longer re-times issued tokens; pre-1.0 rows fall back to the config. Existing installs: `rails g devise_api:upgrade` (KI-8)
- **Breaking:** minimum supported versions are now Ruby 3.1, Rails 7.0 and Devise 4.8 (previously declared Ruby 2.7 / Rails 6.0 / Devise 4.7.2, which were never tested; Devise 4.7.x raised `NoMethodError` on lockable sign-in because `reset_failed_attempts!` only exists since Devise 4.8.0)
- The gem now depends on `railties`, `actionpack` and `activerecord` instead of the whole `rails` gem
- CI runs the full suite on every supported Rails line (7.0, 7.1, 7.2, 8.0, 8.1) and on pull requests

- `ErrorResponse#status` returns `:unprocessable_content` instead of `:unprocessable_entity` for 422 errors on Rack >= 3.1 (removes Rack's deprecation warning; still `:unprocessable_entity` on Rack 2.2). The HTTP status code is unchanged
- The gem package now ships only runtime code plus README/CHANGELOG/LICENSE (it previously included `docs/`, `CLAUDE.md`, `.claude/`, `Gemfile.lock` and CI config)

- **Breaking:** the dry-types module moved from a top-level `::Types` to `Devise::Api::Types`, so the gem no longer defines or mixes Dry types into a global constant in host apps. Services inheriting `Devise::Api::BaseService` can keep writing `Types::Hash` (`BaseService::Types` aliases it); code that referenced the gem's `::Types` elsewhere must use `Devise::Api::Types`

### Fixed
- Requiring the gem no longer loads `ActiveRecord::Base` during `Bundler.require`. Previously `config.active_record.*` settings made in the host app's `config/initializers/*` (e.g. `new_framework_defaults_*.rb`) were silently ignored, and the token model's own associations captured `base_token_model` before the host initializer set it. `Devise::Api::Token` now lives in `app/models` and is autoloaded

## [0.3.1] - 2026-08-25

### Changed
- Upgraded the development/test dependency tree to current stable versions (Rails 8.1, devise 5.0, puma 7, sqlite3 2, rspec-rails 8, rubocop 1.90), resolving the open Dependabot alerts; runtime gemspec constraints for host apps are unchanged (Ruby >= 2.7, Rails >= 6.0) (#58)
- CI now tests against Ruby 3.2/3.3/3.4/4.0 (Rails 8 requires Ruby >= 3.2)

## [0.3.0] - 2026-08-25

### Added
- Refresh token rotation with reuse detection behind `refresh_token.rotation_enabled` (default `false`): each refresh revokes the presented refresh token, and presenting an already-rotated/revoked refresh token revokes the whole token family (SEC-2)
- Paranoid mode behind `paranoid` (default `false`): unknown accounts and wrong passwords both return the generic `invalid_authentication` error with no lockable/confirmable details, preventing account enumeration (SEC-5)
- `error_response.verbose_account_state` (default `true`): set to `false` to omit the `lockable`/`confirmable` metadata blocks from error responses (SEC-7)
- `Devise::Api::Token#revoke!` and `#revoke_family!` helpers
- New `invalid_login` error (HTTP 400) returned instead of `invalid_email` when the model's `authentication_keys` do not include `:email`
- Lockable error responses now include the correctly spelled `failed_attempts` key alongside the deprecated `failed_attemps` (the misspelling will be removed in the next major release)
- `access_token`, `refresh_token` and `previous_refresh_token` are added to the host app's `filter_parameters`, and the token model filters them from `#inspect` output (GH-51)

### Changed
- **Breaking-ish:** `POST /<scope>/tokens/refresh` with an unknown refresh token now returns `invalid_refresh_token` (HTTP 400) instead of `invalid_token` (HTTP 401)
- The install generator's migration now creates **unique** indexes on `access_token` and `refresh_token`; token creation rescues `ActiveRecord::RecordNotUnique` and retries with a fresh token (SEC-4). Existing installs should add a migration:
  ```ruby
  remove_index :devise_api_tokens, :access_token
  remove_index :devise_api_tokens, :refresh_token
  add_index :devise_api_tokens, :access_token, unique: true
  add_index :devise_api_tokens, :refresh_token, unique: true
  ```
- `current_devise_api_refresh_token` is now memoized in the shared controller helpers (the duplicate controller-level override was removed)
- Internal time handling standardized on `Time.current`

### Removed
- Vestigial RBS stub (`sig/devise/api.rbs`)

## [0.2.0] - 2024-09-27

- Resource lookup uses the model's `authentication_keys` instead of hardcoding `email` (#46)
- Fixed nil memoization of `current_devise_api_token` / `current_devise_api_refresh_token` (#48)
- Fixed the translation key for the unconfirmed signup message (#49)

## [0.1.3] - 2023-08-08

- Fixed `AbstractController::DoubleRenderError` on refresh (#29)
- Allowed defining extra fields for sign up via `sign_up.extra_fields` (#36, #38)
- Disabled parameter wrapping in `TokensController` (#42)

## [0.1.2] - 2023-05-30

- Added `sign_up.enabled` option to disable the sign up endpoint (#15)
- Fixed refresh behavior (#14)
- Fixed undefined variable error in the controller helper (#25)
- Migration template respects the configured primary/foreign key types (#23)

## [0.1.1] - 2023-01-14

- Fixed invalid strategy error (#2)

## [0.1.0] - 2023-01-14

- First public release: `:api` Devise module with token sign up / sign in / refresh / revoke / info endpoints (#1)

## [0.0.0] - 2023-01-09

- Initial release
