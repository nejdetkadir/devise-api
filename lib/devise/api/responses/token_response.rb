# frozen_string_literal: true

module Devise
  module Api
    module Responses
      class TokenResponse
        attr_reader :request, :token, :action, :resource_owner

        ACTIONS = %i[
          sign_in
          sign_up
          refresh
          revoke
          info
        ].freeze

        ACTIONS.each do |act|
          define_method("#{act}_action?") do
            action.eql?(act)
          end
        end

        # resource_owner is only passed explicitly when there is no token (sign up of a not-yet-active owner)
        def initialize(request, token:, action:, resource_owner: token&.resource_owner)
          @request = request
          @token = token
          @action = action
          @resource_owner = resource_owner
        end

        def body
          return {} if revoke_action?
          return signed_up_body if sign_up_action?
          return info_body if info_action?

          default_body
        end

        def default_body
          return { resource_owner: default_resource_owner } if token.nil?

          {
            token: token.plaintext_access_token,
            refresh_token: Devise.api.config.refresh_token.enabled ? token.plaintext_refresh_token : nil,
            expires_in: token.expires_in,
            token_type: ::Devise.api.config.authorization.scheme,
            resource_owner: default_resource_owner
          }.compact
        end

        def default_resource_owner
          serializer = Devise.api.config.resource_owner_serializer
          return serializer.call(resource_owner, request) if serializer

          keys_to_extract = %i[id email created_at updated_at]
          if Devise.api.config.sign_up.extra_fields.present?
            keys_to_extract |= Devise.api.config.sign_up.extra_fields.map(&:to_sym)
          end

          resource_owner.slice(*keys_to_extract)
        end

        def status
          return :created if sign_up_action?
          return :no_content if revoke_action?

          :ok
        end

        private

        def signed_up_body
          return default_body unless resource_owner.class.supported_devise_modules.confirmable?

          message = if resource_owner.confirmed?
                      nil
                    else
                      I18n.t('devise.api.error_response.registerable.signed_up_but_unconfirmed')
                    end

          default_body.merge(confirmable: { confirmed: resource_owner.confirmed?, message: message }.compact)
        end

        def info_body
          default_body[:resource_owner]
        end
      end
    end
  end
end
