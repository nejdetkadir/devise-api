# frozen_string_literal: true

# Default development Gemfile: latest Rails + Devise. Older supported Rails lines are tested
# through gemfiles/rails_*.gemfile (see docs/testing.md).
source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

gemspec

gem 'devise', '~> 5.0'
gem 'rails', '~> 8.1.0'

# RSpec for Rails [https://github.com/rspec/rspec-rails]
gem 'rspec-rails', '~> 8.0'

# Use sqlite3 as the database for Active Record
gem 'sqlite3', '~> 2.0'

# RuboCop is a Ruby code style checking and code formatting tool [https://github.com/rubocop/rubocop]
gem 'rubocop', '~> 1.21', require: false

# Use the Puma web server [https://github.com/puma/puma]
gem 'puma', '~> 7.0', '>= 7.2.1'

eval_gemfile 'gemfiles/common.rb'
