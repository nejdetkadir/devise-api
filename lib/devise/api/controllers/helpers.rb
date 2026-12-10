# frozen_string_literal: true

require 'active_support/concern'

module Devise
  module Api
    module Controllers
      module Helpers
        extend ActiveSupport::Concern

        # Renders a 401 error unless the request carries an active access token whose owner is active for
        # authentication. Pass a Devise scope (e.g. :user) or a model class to only accept that model's tokens;
        # without one, tokens of any `devise :api` model are accepted.
        def authenticate_devise_api_token!(scope = nil)
          token = current_devise_api_token
          error = devise_api_token_error(token, scope)
          return if error.nil?

          record = error == :inactive_resource_owner ? token.resource_owner : nil
          error_response = Devise::Api::Responses::ErrorResponse.new(request, error: error, record: record,
                                                                              resource_class: record&.class)
          render json: error_response.body, status: error_response.status
        end

        def current_devise_api_refresh_token
          return @current_devise_api_refresh_token if defined?(@current_devise_api_refresh_token)

          token = find_devise_api_token
          devise_api_token_model = Devise.api.config.base_token_model.constantize
          @current_devise_api_refresh_token = devise_api_token_model.find_by(refresh_token: token)
        end

        def current_devise_api_token
          return @current_devise_api_token if defined?(@current_devise_api_token)

          token = find_devise_api_token
          devise_api_token_model = Devise.api.config.base_token_model.constantize
          @current_devise_api_token = devise_api_token_model.find_by(access_token: token)
        end

        def current_devise_api_user
          current_devise_api_token&.resource_owner
        end

        private

        # True when the token belongs to the given Devise scope (:user) or model class; any token matches a nil scope
        def devise_api_token_in_scope?(token, scope)
          return true if scope.nil?

          resource_class = scope.is_a?(Class) ? scope : ::Devise.mappings.fetch(scope.to_sym).to
          token.resource_owner.is_a?(resource_class)
        end

        # The token itself when it is present and belongs to the scope, nil otherwise
        def scoped_devise_api_token(token, scope)
          token if token.present? && devise_api_token_in_scope?(token, scope)
        end

        def devise_api_resource_owner_active?(resource_owner)
          return true unless Devise.api.config.require_active_resource_owner

          resource_owner.active_for_authentication?
        end

        def devise_api_token_error(token, scope)
          return :invalid_token if scoped_devise_api_token(token, scope).nil?
          return :expired_token if token.expired?
          return :revoked_token if token.revoked?

          :inactive_resource_owner unless devise_api_resource_owner_active?(token.resource_owner)
        end

        def extract_devise_api_token_from_params
          params[Devise.api.config.authorization.params_key]
        end

        def extract_devise_api_token_from_headers
          token = request.headers[Devise.api.config.authorization.key]
          unless token.blank?
            token = begin
              token.gsub(/^#{Devise.api.config.authorization.scheme} /,
                         '')
            rescue StandardError
              token
            end
          end
          token
        end

        def find_devise_api_token
          case Devise.api.config.authorization.location
          when :header
            extract_devise_api_token_from_headers
          when :params
            extract_devise_api_token_from_params
          when :both
            extract_devise_api_token_from_params || extract_devise_api_token_from_headers
          else
            raise ArgumentError, 'Invalid authorization location, must be :header, :params or :both'
          end
        end
      end
    end
  end
end
