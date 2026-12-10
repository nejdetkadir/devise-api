# frozen_string_literal: true

require 'devise'
require 'active_support/concern'
require_relative 'api/configuration'
require_relative 'api/types'
require_relative 'api/version'
require_relative 'api/token_authentication'
require_relative 'api/controllers/helpers'
require_relative 'api/strategies/token'
require_relative 'api/responses/account_state_details'
require_relative 'api/responses/error_response'
require_relative 'api/responses/token_response'
require_relative 'api/generators/install_generator'
require_relative 'api/generators/upgrade_generator'

# rubocop:disable Style/ClassVars
module Devise
  mattr_accessor :api
  @@api = Devise::Api::Configuration.new

  module Models
    module Api
      extend ActiveSupport::Concern

      included do
        has_many :access_tokens,
                 class_name: Devise.api.config.base_token_model,
                 dependent: :destroy,
                 as: :resource_owner
      end

      class_methods do
        def supported_devise_modules
          devise_modules.inquiry
        end
      end

      # Issues an access/refresh token pair outside the HTTP endpoints — seeds, tests, an OmniAuth callback.
      # Returns the token with #plaintext_access_token / #plaintext_refresh_token set (the only time the raw values
      # are available). Raises ActiveRecord::RecordInvalid if the token cannot be saved. Trusted server-side code:
      # api.authorize_token_issuance and the active-owner check are not consulted.
      def create_devise_api_token!
        result = Devise::Api::TokensService::Create.new(resource_owner: self).call
        return result.success if result.success?

        raise ActiveRecord::RecordInvalid, result.failure[:record]
      end

      # Issues a personal access token: named, not refreshable, valid for expires_in (seconds or a Duration) or
      # forever when nil. Returns the token with #plaintext_access_token set — show it to the user once; it is
      # stored hashed. List with `access_tokens.personal`, revoke with `token.revoke!`.
      def create_devise_api_personal_token!(name:, expires_in: nil)
        token_model = Devise.api.config.base_token_model.constantize
        access_tokens.create!(kind: 'personal', name: name, expires_in: expires_in&.to_i,
                              plaintext_access_token: token_model.generate_uniq_access_token(self))
      end
    end
  end

  module Api; end

  # The :devise_api_token Warden strategy is registered for every :api scope but stays inert unless
  # api.warden_strategy is enabled (see Devise::Api::Strategies::Token)
  add_module :api,
             strategy: :devise_api_token,
             no_input: true,
             controller: :tokens,
             route: { api: %i[revoke refresh sign_up sign_in info] }
end
# rubocop:enable Style/ClassVars

ActiveSupport.on_load(:action_controller) do
  include Devise::Api::Controllers::Helpers
end

require_relative 'api/rails/engine'
require_relative 'api/rails/routes'
