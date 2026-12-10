# frozen_string_literal: true

require 'devise/strategies/base'

module Devise
  module Api
    module Strategies
      # Opt-in (api.warden_strategy) Warden strategy so Devise's own helpers — authenticate_user!, current_user,
      # user_signed_in? — accept devise-api access tokens. Registered for every `devise :api` scope; inert while
      # the setting is off or the request carries no token.
      class Token < ::Devise::Strategies::Base
        include Devise::Api::TokenAuthentication

        def valid?
          Devise.api.config.warden_strategy && find_devise_api_token.present?
        end

        # Bearer tokens authenticate each request on their own: never write the user into the session
        def store?
          false
        end

        def authenticate!
          token = Devise.api.config.base_token_model.constantize.find_by_access_token(find_devise_api_token)
          error = devise_api_token_error(token, mapping.to)
          return fail!(I18n.t("devise.api.error_response.#{error}")) if error

          # Devise's trackable hook would otherwise count every API request as a sign in
          env['devise.skip_trackable'] = true
          record_devise_api_token_use(token)
          success!(token.resource_owner)
        end

        private

        # TokenAuthentication reads headers through ActionDispatch's request (Warden's is a plain Rack::Request)
        def request
          @request ||= ActionDispatch::Request.new(env)
        end

        def params
          request.params
        end
      end
    end
  end
end

Warden::Strategies.add(:devise_api_token, Devise::Api::Strategies::Token)
