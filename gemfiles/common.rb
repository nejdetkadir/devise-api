# frozen_string_literal: true

# Development/test dependencies shared by the root Gemfile and every gemfiles/rails_*.gemfile.
# Rails-coupled gems (rails, devise, rspec-rails, sqlite3) are pinned per gemfile instead.

# Rake is a Make-like program implemented in Ruby [https://github.com/ruby/rake]
gem 'rake', '~> 13.0'

# Behaviour Driven Development for Ruby [https://github.com/rspec/rspec-metagem]
gem 'rspec', '~> 3.0'

# Pretty print Ruby objects with proper indentation and colors [https://github.com/awesome-print/awesome_print]
gem 'awesome_print'

# Pry is a runtime developer console and IRB alternative with powerful introspection capabilities [https://github.com/pry/pry]
gem 'pry', '~> 0.14'

# The original asset pipeline for Rails [https://github.com/rails/sprockets-rails]
gem 'sprockets-rails'

# A library for setting up Ruby objects as test data [https://github.com/thoughtbot/factory_bot]
gem 'factory_bot', '~> 6.2', '>= 6.2.1'

# A library for generating fake data such as names, addresses, and phone numbers [https://github.com/faker-ruby/faker]
gem 'faker', '~> 3.1'

# Strategies for cleaning databases in Ruby [https://github.com/DatabaseCleaner/database_cleaner]
gem 'database_cleaner', '~> 2.0', '>= 2.0.1'

# Code coverage analysis tool for Ruby [https://github.com/simplecov-ruby/simplecov]
gem 'simplecov', '~> 0.22', require: false

# OpenStruct implementation, no longer a default gem since Ruby 3.5 [https://github.com/ruby/ostruct]
gem 'ostruct'
