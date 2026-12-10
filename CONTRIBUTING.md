# Contributing to devise-api

Thanks for helping! Bug reports, docs fixes and pull requests are all welcome.

## Before you start

- Questions and "how do I…?" — check the [how-to guides](docs/README.md#how-to-guides--solve-a-specific-problem) first; open an issue if they do not cover your case.
- Security issues — never in public issues; see [SECURITY.md](SECURITY.md).
- Larger changes — open an issue to discuss the approach first. The plan of record is [docs/roadmap.md](docs/roadmap.md).

## Development setup

```bash
git clone https://github.com/nejdetkadir/devise-api.git
cd devise-api
bin/setup                 # bundle install
bundle exec rake          # full suite + RuboCop, exactly what CI runs
```

The suite runs against the dummy Rails app in `spec/dummy` (sqlite, no external services). CI repeats it on every supported Rails line; to run one locally:

```bash
BUNDLE_GEMFILE=gemfiles/rails_7_0.gemfile bundle install
BUNDLE_GEMFILE=gemfiles/rails_7_0.gemfile bundle exec rake rspec
```

## What a pull request needs

1. **Tests.** Behavior changes come with request specs (`spec/requests/`); services with monad-contract specs. Coverage is 100% line and branch — keep it there.
2. **Docs.** Docs are part of the contract: update the matching page in `docs/` (and the README if users see the change), add a `CHANGELOG.md` entry under *Unreleased*, and an `UPGRADING.md` note for anything breaking. Then regenerate the LLM bundle: `ruby script/llms_full.rb > llms-full.txt` (CI checks it).
3. **Green `bundle exec rake`.** No new `rubocop:disable` comments — extract a method or concern instead.
4. **Conventional commit style** for the title: `feat: …`, `fix: …`, `docs: …`, `chore(ci): …`, with `!` for breaking changes.

The rules and repository map in [AGENTS.md](AGENTS.md) apply to humans too, and are a good tour of the codebase. Architecture overview: [docs/architecture.md](docs/architecture.md).

By contributing you agree to follow the [code of conduct](CODE_OF_CONDUCT.md).
