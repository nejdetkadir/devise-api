# frozen_string_literal: true

module Devise
  module Api
    # Helpers for host-app request/integration tests.
    #
    #   # RSpec (spec/rails_helper.rb)
    #   require 'devise/api/test_helpers'
    #   RSpec.configure { |config| config.include Devise::Api::TestHelpers, type: :request }
    #
    #   # Minitest (test/test_helper.rb)
    #   require 'devise/api/test_helpers'
    #   class ActionDispatch::IntegrationTest
    #     include Devise::Api::TestHelpers
    #   end
    #
    #   get '/orders', headers: devise_api_auth_headers(user)
    module TestHelpers
      # Authorization header for the resource owner. Issues a fresh token pair unless one is given (a token you
      # created yourself must still carry its raw values, i.e. come from create_devise_api_token!).
      # token_type: :access_token (default) or :refresh_token (for POST /<scope>/tokens/refresh).
      def devise_api_auth_headers(resource_owner, token: nil, token_type: :access_token)
        token ||= resource_owner.create_devise_api_token!
        raw = token.public_send("plaintext_#{token_type}")
        raise ArgumentError, "the token's raw #{token_type} is unknown (was it reloaded from the database?)" if raw.nil?

        config = Devise.api.config.authorization
        { config.key => "#{config.scheme} #{raw}" }
      end
    end
  end
end
