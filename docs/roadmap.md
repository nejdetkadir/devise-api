# Roadmap to 1.0

Status: **agreed plan**, 2026-12-11. Built from an end-to-end analysis (code review, behavior probes, a Docker compatibility matrix, 126 real dependent repos, competitor research). Every finding below was verified by a test run, a probe, or a primary source — the evidence column says which. Update this file as items land (link the PR, move to *Done*).

## Decisions

| # | Decision | Why (evidence) |
|---|---|---|
| D1 | Support **Rails >= 7.0, Ruby >= 3.1, Devise >= 4.8** and test every supported Rails line in CI | 0 of 115 public lockfiles use Rails 6.x or Ruby 2.7 (Rails 7.0: 41, 7.1: 54, 7.2: 6, 8.0: 11, 8.1: 3). Docker matrix: Rails 7.0–8.1 × Ruby 3.1–4.0 pass. Devise 4.7.x is broken (see B4). |
| D2 | Security bugs B2/B3 are fixed **default-on** and announced as security fixes | They are bugs, not features; dependents never change config (nobody touched `base_controller`, `base_token_model`, `authorization.location` in 126 repos), so opt-in would leave almost everyone exposed. |
| D3 | `authenticate_user!` / `current_user` support via an **opt-in Warden strategy** (`store: false`), default off | 12 repos hand-wrote a `current_user` bridge (Pundit, PaperTrail, GraphQL context); issues #41, #47. Opt-in keeps the "no Warden by default" behavior and avoids devise-jwt's session-store class of bugs. |
| D4 | **One major release: 1.0.0** — breaking changes, fixes and features ship together (no 0.3.x/0.4 interim) | Maintainer decision. Mitigation: a thorough `UPGRADING.md`; the maintainer chose to skip a release candidate (2026-12-21) (66% of dependents are on 0.1.3). |
| D5 | Docs stay **in-repo markdown** (single source of truth) + `AGENTS.md` + `llms.txt` / `llms-full.txt`, Diátaxis structure | No extra build pipeline; agent-friendly by construction. Doorkeeper already ships AGENTS.md; no Devise-token competitor ships llms.txt from its repo. |
| D6 | Out of scope: JWT (#18), Mongoid (#39), built-in 2FA/OTP (#53 → hook + recipe), OAuth provider | Focus: opaque, revocable, DB-backed tokens on ActiveRecord. Doorkeeper/rodauth own the broader space. |

## Verified findings driving the plan

### Bugs

| ID | Finding | Evidence |
|---|---|---|
| B1 | Requiring the gem loads `ActiveRecord::Base` at `Bundler.require` time (`lib/devise/api/token.rb`), so `config.active_record.*` set in `config/initializers/*` (e.g. `new_framework_defaults_*.rb`) is **silently ignored** in every host app. Same root cause: `Token`'s self-associations capture `base_token_model` before the host initializer runs. | Boot probe: initializer sets `partial_inserts = :probe` → with gem `false`, without gem `:probe`. |
| B2 | Tokens of locked/unconfirmed (inactive) owners keep authenticating, and `/refresh` mints new pairs for them. | Request probe: locked user → `/home` 200, `/refresh` 200 + new token. |
| B3 | No scope isolation: an `AdminUser` token is accepted by `GET /users/tokens/info` and refreshed by `POST /users/tokens/refresh`; `authenticate_devise_api_token!` accepts any model's token. | Request probe: 200 on both. |
| B4 | Gemspec says `devise >= 4.7.2`, but `SignIn` calls `reset_failed_attempts!` (added in devise 4.8.0) → `NoMethodError` on every lockable sign-in. | Docker run on devise 4.7.2; devise source v4.7.3 lacks the method, v4.8.0 has it. |
| B5 | `devise_parameter_sanitizer.permit(:sign_up, …)` is ignored; extra sign-up fields need `sign_up.extra_fields` or a controller subclass. | Probe; issues #10, #32, #52; 7 dependents override `sign_up_params`. |
| B6 | Sign-in checks only the password; no hook to block token issuance (2FA, custom account state). | The most serious production dependent documents and patches a 2FA bypass in its own `TokensController` subclass. |
| B7 | The gem package ships 21 non-runtime files (`.claude/`, `CLAUDE.md`, `docs/` incl. the security review, `Gemfile.lock`, …). | `gem build` + package listing. |
| B8 | `:unprocessable_entity` triggers Rack 3.1+ deprecation warnings. | Rails 7.1+ runs. |
| B9 | Expired/revoked token rows are never pruned. | Code; 0 of 126 dependents run a cleanup job. |
| B10 | The gem defines a top-level `::Types` constant (`include Dry.Types()`). | Code. (A suspected GraphQL `Types` collision was tested and **refuted** — it is namespace pollution only.) |

### Compatibility matrix (Docker, full suite, 321 examples)

| Ruby | Rails | Devise | Result |
|---|---|---|---|
| 3.1 | 7.0 | 4.8.1, 5.0.4 | pass |
| 3.2 | 7.1 | 4.9.4, 5.0.4 | pass |
| 3.3 | 7.2 | 4.9.4, 5.0.4 | pass |
| 3.4 | 8.0 / 8.1 | 5.0.4 | pass |
| 4.0 | 8.1 | 5.0.4 | pass |
| 3.4 | 8.0 / 8.1 | 4.9.4 | 23 failures — devise 4.9 + Rails 8 lazy route loading (devise-side; document "use devise 5 on Rails 8") |

Today CI tests only Rails 8.1, and the dummy app does not boot on Rails < 8.1 (`load_defaults 8.1`, `Schema[7.0]`).

### Who uses devise-api (126 public dependent repos)

- Mostly learners and side projects building a JSON API for a separate client: 112/126 have 0 stars; 80/115 are `api_only`; 32 have a React/Vue/Svelte frontend in-repo; 4 mobile clients. One tutorial drives adoption (a YouTube video, ~12k views; 19 repos contain its code).
- **26% install from git `main`** because releases were 13 and 23 months apart.
- Hand-written workarounds: `current_user` bridge (12), test helpers (12), extra sign-up fields (7), response reshaping via `prepend` + manual `require` (5), copied controller actions (3), JSON password reset/confirmation (2).

### Competitive position

devise-api is the only Devise-based option with refresh tokens and reuse detection: devise-jwt rejects refresh tokens by design (#7), devise_token_auth's refresh request has been open since 2015 (#377), Doorkeeper does not link refresh chains, and Rails core declined token auth in the generator (rails/rails#54279). Gaps vs. competitors: hashed token storage, `current_user` integration, JSON password flows, personal tokens, test helpers, agent-facing docs. Largest addressable audience: devise_token_auth users (~350k downloads/30 days) whose top pain points (per-request token churn, JSON column storage, slow Rails/Devise support) are devise-api's strengths.

## 1.0.0 work plan

Ordered so each step is a reviewable PR on green CI. ⚠️ = breaking (must appear in `UPGRADING.md`).

### M1 — Foundation

1. **CI matrix + support floor** (D1): Appraisal gemfiles for Rails 7.0/7.1/7.2/8.0/8.1 (+ devise 4.9 and 5 where valid), dummy app made version-agnostic, run on `pull_request` too. Gemspec: Ruby >= 3.1; depend on `railties`/`activerecord`/`actionpack` >= 7.0 instead of all of `rails`; devise >= 4.8. ⚠️
2. **Fix early ActiveRecord load** (B1): move `Devise::Api::Token` to `app/models` (autoloaded); boot-order regression spec.
3. **Packaging & warnings** (B7, B8): whitelist `spec.files` (`lib`, `app`, `config`, README, CHANGELOG, LICENSE); use `:unprocessable_content` where available.
4. **Namespace `Types`** (B10): `Devise::Api::Types`. ⚠️ (host services that inherit `BaseService` and use bare `Types::`)

### M2 — Security

5. **Reject inactive owners** (B2, D2): `authenticate_devise_api_token!`, `refresh`, and `info` check `active_for_authentication?`; new error type. ⚠️
6. **Scope isolation** (B3, D2): token endpoints only accept tokens whose owner matches the route's `resource_class`; helper gains an optional scope (e.g. `authenticate_devise_api_token!(:user)`). ⚠️
7. **Pre-issue hook** (B6): a single place to veto issuing a token (2FA pending, custom state) for sign-in, sign-up and refresh; documented OTP recipe (#53).
8. **Hashed token storage** (SEC-1): store digests, return raw tokens once; upgrade generator + migration path for existing rows. ⚠️
9. **Secure defaults**: `authorization.location = :header`, `refresh_token.rotation_enabled = true`, remove `failed_attemps`, snapshot refresh TTL per row (KI-8). ⚠️

### M3 — Developer experience

10. **Honor `devise_parameter_sanitizer`** (B5; closes #52).
11. **Public token-issuing API + test helpers**: e.g. `user.create_devise_api_token!` and RSpec/Minitest helpers for auth headers (replaces the 12 hand-written helpers).
12. **Response customization config**: a supported way to shape `resource_owner` / token bodies without `prepend` + manual `require`.
13. **Token pruning** (B9): model scope + `rake devise_api:tokens:prune` (+ optional job).
14. **Opt-in Warden strategy** (D3).

### M4 — Features

15. **Personal access tokens**: named, long-lived, non-refreshable, individually revocable (+ last-used tracking; scopes TBD in design). Design note before code. (#50)
16. **JSON password reset & confirmation endpoints** (opt-in routes, recoverable/confirmable). (#35, #37)

### M5 — Docs, community, release

17. **Docs overhaul** (D5): fix the drift found in the analysis (README error example, "never cached at boot" claim, `extending.md` base-model claim, outdated `development.md`); restructure into tutorial / how-to recipes / reference / explanation; `AGENTS.md` (+ `CLAUDE.md` pointing to it), `llms.txt`, `llms-full.txt`; recipes: Pundit, GraphQL, ActionCable, React SPA, mobile client, OmniAuth → token, rack-attack, 2FA hook; migration guides from devise_token_auth and devise-jwt; `UPGRADING.md` (0.x → 1.0).
18. **Community health**: `CONTRIBUTING.md`, `SECURITY.md`, issue/PR templates, GitHub Release for v0.3.1, issue replies (#18, #39, #52, #53 — drafts reviewed by the maintainer before posting).
19. **Release**: `1.0.0`, directly; afterwards a predictable release cadence so nobody needs to track `main`.

## Done

- M1-1 CI matrix + support floor — #60
- M1-2 Fix early ActiveRecord load (B1) — #61
- M1-3 Packaging & Rack 422 warning (B7, B8) — #62
- M1-4 Namespace dry-types (B10) — #63
- M2-5 + M2-6 Reject inactive owners (B2) and enforce scope isolation (B3) — #64
- M2-7 Token issuance hook (B6) — #65
- M2-8 Hashed token storage (SEC-1) + `devise_api:upgrade` + UPGRADING.md — #66
- M2-9 Secure defaults (header-only, rotation on), `failed_attemps` removed, refresh TTL snapshot (KI-8) — #67
- M3-10 Honor `devise_parameter_sanitizer` (B5) — #68
- M3-11 `create_devise_api_token!` + `Devise::Api::TestHelpers` — #69
- M3-12 `resource_owner_serializer` — #70
- M3-13 Token pruning (B9) — #71
- M3-14 Opt-in Warden strategy (D3) — #72
- M4-15 Personal access tokens (scopes deferred: hosts can branch on `token.personal?`; revisit after 1.0 feedback) — #73
- M4-16 JSON password reset & confirmation endpoints — #74
- SEC-13 (found during M5 docs work) Sign up requires `:registerable` — #75
- M5-17 Docs overhaul: Diátaxis structure, tutorial, 10 how-to guides, AGENTS.md, llms.txt / llms-full.txt + doc guard specs, drift fixes — #76
- M5-18 Community health files (CONTRIBUTING, SECURITY, templates) — #77. GitHub Release for v0.3.1 published and branch-protection check names updated on 2026-12-21; issue replies (#18, #39, #52, #53) follow the 1.0.0 publish
- Pre-release check on PostgreSQL 17 and MySQL 8.4 (full suite + 0.3.1 upgrade); made `HashDeviseApiTokens` atomic on MySQL — #79
