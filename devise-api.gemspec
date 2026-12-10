# frozen_string_literal: true

require_relative 'lib/devise/api/version'

# rubocop:disable Layout/LineLength
Gem::Specification.new do |spec|
  spec.name = 'devise-api'
  spec.version = Devise::Api::VERSION
  spec.authors = ['nejdetkadir']
  spec.email = ['nejdetkadir.550@gmail.com']

  spec.summary = 'Token-based API authentication for Devise: opaque access + refresh tokens via a `devise :api` module.'
  spec.description = 'devise-api adds sign up, sign in, refresh, revoke and info token endpoints to any Devise model with one `devise :api` line. Tokens are opaque, stored in your database and revocable at any time; refresh tokens support rotation with reuse detection. Controller helpers protect the rest of your API, and token lifetimes, generators, callbacks, and base classes are configurable.'
  spec.homepage = "https://github.com/nejdetkadir/#{spec.name}"
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.1.0'

  spec.metadata['source_code_uri'] = spec.homepage
  spec.metadata['bug_tracker_uri'] = "#{spec.homepage}/issues"
  spec.metadata['changelog_uri'] = "#{spec.homepage}/blob/main/CHANGELOG.md"

  # Ship only runtime code plus the user-facing docs; contributor/agent material (docs/, CLAUDE.md, .claude/, CI
  # config, lockfiles) stays in the repository.
  spec.files = Dir.chdir(__dir__) do
    Dir['{app,config,lib}/**/*', 'CHANGELOG.md', 'LICENSE', 'README.md', 'UPGRADING.md'].select { |f| File.file?(f) }
  end
  spec.require_paths = ['lib']

  # Supported range is verified in CI by gemfiles/rails_*.gemfile (see docs/testing.md).
  # devise >= 4.8.0: SignIn relies on Lockable#reset_failed_attempts!, added in devise 4.8.0.
  spec.add_dependency 'actionpack', '>= 7.0'
  spec.add_dependency 'activerecord', '>= 7.0'
  spec.add_dependency 'devise', '>= 4.8.0'
  spec.add_dependency 'dry-configurable', '~> 1.0', '>= 1.0.1'
  spec.add_dependency 'dry-initializer', '>= 3.1.1'
  spec.add_dependency 'dry-monads', '>= 1.6.0'
  spec.add_dependency 'dry-types', '>= 1.7.0'
  spec.add_dependency 'railties', '>= 7.0'
end
# rubocop:enable Layout/LineLength
