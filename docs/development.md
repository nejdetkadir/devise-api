# Development Guide

## Setup

```bash
bin/setup            # bundle install (+ any local setup)
bin/console          # IRB with the gem loaded
```

Requirements: Ruby >= 3.1, Bundler. The default `Gemfile` targets the latest Rails + Devise (Rails 8.1 needs Ruby >= 3.2); older supported Rails lines have their own bundles in `gemfiles/` (see [testing.md](testing.md)). The test suite needs no external services (sqlite3 in-repo dummy app).

## Everyday commands

```bash
bundle exec rake                 # DEFAULT task = rspec + rubocop; the pre-push check
bundle exec rake rspec           # tests only
bundle exec rubocop              # lint only (or: bundle exec rubocop -a for safe autocorrect)
bundle exec rubocop --config .rubocop.yml --parallel   # exactly what CI runs
```

Style highlights (`.rubocop.yml`): target Ruby 3.1, single quotes, 120-char lines, `Style/Documentation` off, method/ABC limits at 30. The codebase currently has no `rubocop:disable` comments — prefer refactoring (extracted helpers, constants) over adding them.

## Documentation

User docs follow Diátaxis under `docs/` (`tutorials/`, `how-to/`, reference pages, explanation pages; index in `docs/README.md`). Agent/contributor rules live in `AGENTS.md` (`CLAUDE.md` imports it). `llms.txt` is the hand-written index for LLM tools; `llms-full.txt` is generated — run `ruby script/llms_full.rb > llms-full.txt` after editing README or any doc it includes. `spec/docs/documentation_spec.rb` fails CI when `llms-full.txt` is stale, a relative Markdown link is broken, or `llms.txt` lists a missing file.

## Repo conventions

- Every Ruby file starts with `# frozen_string_literal: true`.
- Library code resolves the token model and controller through `Devise.api.config` — see the invariants in [architecture.md](architecture.md).
- User-facing strings live in `config/locales/en.yml` only (keys under `devise.api.error_response`). The install generator copies this file into host apps as `devise_api.en.yml` — additions are picked up by new installs automatically, but existing apps keep their copied version.
- Commit style in history: conventional-commit-ish prefixes (`feat:`, `fix:`, `docs:`) with PR number suffix, e.g. `fix: nil memoization (#48)`.

## Versioning & release

- Version constant: `lib/devise/api/version.rb`. SemVer; 1.0 is planned in [roadmap.md](roadmap.md).
- `CHANGELOG.md` is maintained per release (Keep a Changelog style) — every user-visible change adds an entry under *Unreleased*.
- Release flow (maintainer): bump `version.rb` → update CHANGELOG → `bundle exec rake release` (tags, pushes, publishes to rubygems.org). The package is an explicit allowlist in the gemspec: `app/`, `config/`, `lib/`, `README.md`, `CHANGELOG.md`, `UPGRADING.md`, `LICENSE`. Contributor/agent material (`docs/`, `CLAUDE.md`, `.claude/`, CI config, lockfiles, `spec/`) never ships — check with `gem build devise-api.gemspec && tar -xOf devise-api-*.gem data.tar.gz | tar -tz`.

## CI

Two workflows, on pushes to `main` and on every pull request:

- `test.yml` — `bundle exec rake rspec` across the support matrix: Rails 7.0 (Ruby 3.1, Devise 4.8), 7.1 (Ruby 3.2, Devise 4.9), 7.2 (Ruby 3.3, Devise 5), 8.0 (Ruby 3.4, Devise 5) via `gemfiles/rails_*.gemfile`, plus the default `Gemfile` (Rails 8.1, Devise 5) on Ruby 3.4 and 4.0.
- `rubocop.yml` — a single `bundle exec rubocop --config .rubocop.yml --parallel` job (Ruby 3.4, root `Gemfile`).

SimpleCov coverage runs with the suite (95% line minimum enforced on full-suite runs — see [testing.md](testing.md)). No scheduled builds, no release automation.

## Pointers for common change types

| Change | Touch points |
|---|---|
| New endpoint action | `rails/routes.rb`, `Devise.add_module` route list in `lib/devise/api.rb`, controller, service, `TokenResponse::ACTIONS`, request specs, [api-reference.md](api-reference.md) |
| New error type | service, `ErrorResponse::ERROR_TYPES` + `#status` mapping, `config/locales/en.yml`, specs, [api-reference.md](api-reference.md) |
| New config setting | `configuration.rb`, use site(s), `configuration_spec.rb`, README config block, [configuration.md](configuration.md) |
| Schema change | generator template, dummy migrations + schema, `Token` model, upgrade migration guidance, [data-model.md](data-model.md) |
