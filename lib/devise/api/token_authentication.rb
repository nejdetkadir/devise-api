# frozen_string_literal: true

module Devise
  module Api
    # Token extraction and validation shared by the controller helpers and the opt-in Warden strategy. Expects
    # `request` (an ActionDispatch::Request) and `params` from the including class.
    module TokenAuthentication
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

      def record_devise_api_token_use(token)
        token.record_use!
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
