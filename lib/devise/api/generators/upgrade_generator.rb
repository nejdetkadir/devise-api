# frozen_string_literal: true

require 'rails/generators'
require 'rails/generators/active_record'

module Devise
  module Api
    module Generators
      # Migrations that bring an existing (0.x) devise_api_tokens table up to date with 1.0. Fresh installs get the
      # final schema from devise_api:install and do not need this. See UPGRADING.md.
      class UpgradeGenerator < ::Rails::Generators::Base
        include ::Rails::Generators::Migration
        source_root File.expand_path('templates/upgrade', __dir__)
        desc 'Generates the migrations that upgrade an existing devise-api installation to 1.0'
        namespace 'devise_api:upgrade'

        def hash_stored_tokens
          migration_template('hash_devise_api_tokens.rb.erb', 'db/migrate/hash_devise_api_tokens.rb',
                             migration_version: migration_version)
        end

        def snapshot_refresh_token_lifetime
          migration_template('add_refresh_token_expires_in_to_devise_api_tokens.rb.erb',
                             'db/migrate/add_refresh_token_expires_in_to_devise_api_tokens.rb',
                             migration_version: migration_version)
        end

        def add_personal_access_tokens
          migration_template('add_personal_access_tokens_to_devise_api_tokens.rb.erb',
                             'db/migrate/add_personal_access_tokens_to_devise_api_tokens.rb',
                             migration_version: migration_version)
        end

        def self.next_migration_number(path)
          ActiveRecord::Generators::Base.next_migration_number(path)
        end

        private

        def migration_version
          "[#{ActiveRecord::VERSION::MAJOR}.#{ActiveRecord::VERSION::MINOR}]"
        end
      end
    end
  end
end
