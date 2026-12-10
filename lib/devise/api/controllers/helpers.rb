# frozen_string_literal: true

require 'active_support/concern'

module Devise
  module Api
    module Controllers
      module Helpers
        extend ActiveSupport::Concern
        include Devise::Api::TokenAuthentication

        # Renders a 401 error unless the request carries an active access token whose owner is active for
        # authentication. Pass a Devise scope (e.g. :user) or a model class to only accept that model's tokens;
        # without one, tokens of any `devise :api` model are accepted.
        def authenticate_devise_api_token!(scope = nil)
          token = current_devise_api_token
          error = devise_api_token_error(token, scope)
          return record_devise_api_token_use(token) if error.nil?

          record = error == :inactive_resource_owner ? token.resource_owner : nil
          error_response = Devise::Api::Responses::ErrorResponse.new(request, error: error, record: record,
                                                                              resource_class: record&.class)
          render json: error_response.body, status: error_response.status
        end

        def current_devise_api_refresh_token
          return @current_devise_api_refresh_token if defined?(@current_devise_api_refresh_token)

          token = find_devise_api_token
          devise_api_token_model = Devise.api.config.base_token_model.constantize
          @current_devise_api_refresh_token = devise_api_token_model.find_by_refresh_token(token)
        end

        def current_devise_api_token
          return @current_devise_api_token if defined?(@current_devise_api_token)

          token = find_devise_api_token
          devise_api_token_model = Devise.api.config.base_token_model.constantize
          @current_devise_api_token = devise_api_token_model.find_by_access_token(token)
        end

        def current_devise_api_user
          current_devise_api_token&.resource_owner
        end
      end
    end
  end
end
