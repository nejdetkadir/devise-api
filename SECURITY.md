# Security policy

## Reporting a vulnerability

Please **do not open a public issue** for security problems. Report them privately through GitHub: [Report a vulnerability](https://github.com/nejdetkadir/devise-api/security/advisories/new).

Include the devise-api, Rails, Devise and Ruby versions, the relevant `config.api.configure` settings, and steps or a request sequence that reproduces the issue. You will get an acknowledgement, and fixes are released with a GitHub security advisory crediting the reporter (unless you prefer otherwise).

## Supported versions

Security fixes are released for the latest version. Upgrading from 0.x: see [UPGRADING.md](UPGRADING.md).

## Scope

The threat model and every past finding (SEC-*) are documented in [docs/analysis/security-review.md](docs/analysis/security-review.md). Rate limiting is intentionally left to the host application — see [docs/how-to/rate-limiting.md](docs/how-to/rate-limiting.md).
