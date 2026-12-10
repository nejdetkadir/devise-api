# frozen_string_literal: true

module Devise
  module Api
    module Responses
      # HTTP 422. Rack 3.1 renamed the symbol (:unprocessable_entity is deprecated and warns); Rack 2.2,
      # used by Rails 7.0, only knows the old name.
      def self.unprocessable_status(codes = ::Rack::Utils::SYMBOL_TO_STATUS_CODE)
        codes.key?(:unprocessable_content) ? :unprocessable_content : :unprocessable_entity
      end

      class ErrorResponse
        include AccountStateDetails

        attr_reader :request, :error, :record, :resource_class

        ERROR_TYPES = %i[
          invalid_token
          expired_token
          expired_refresh_token
          revoked_token
          refresh_token_disabled
          sign_up_disabled
          invalid_refresh_token
          invalid_email
          invalid_login
          invalid_resource_owner
          resource_owner_create_error
          devise_api_token_create_error
          devise_api_token_revoke_error
          invalid_authentication
          inactive_resource_owner
          token_issuance_denied
          password_reset_error
          confirmation_error
        ].freeze

        UNAUTHORIZED_ERRORS = %i[
          invalid_token expired_token expired_refresh_token revoked_token invalid_authentication inactive_resource_owner
          token_issuance_denied
        ].freeze

        UNPROCESSABLE_STATUS = Responses.unprocessable_status

        BAD_REQUEST_ERRORS = %i[
          invalid_email invalid_login invalid_refresh_token refresh_token_disabled sign_up_disabled
          invalid_resource_owner
        ].freeze

        ERROR_TYPES.each do |error_type|
          method_name = error_type.end_with?('_error') ? error_type : "#{error_type}_error"

          define_method("#{method_name}?") do
            error.eql?(error_type)
          end
        end

        # status overrides the per-type mapping (used for host-defined codes from api.authorize_token_issuance)
        def initialize(request, error:, record: nil, resource_class: nil, status: nil)
          @request = request
          @error = error
          @record = record
          @resource_class = resource_class
          @status_override = status
        end

        def body
          {
            error: error,
            error_description: error_description,
            lockable: devise_lockable_info,
            confirmable: devise_confirmable_info
          }.compact
        end

        def status
          return @status_override if @status_override
          return :unauthorized if unauthorized_status?
          return :bad_request if bad_request_status?

          UNPROCESSABLE_STATUS
        end

        private

        def error_description
          return [message_for(error)] if record.blank?
          return account_state_description if invalid_authentication_error? || inactive_resource_owner_error?

          record.errors.full_messages
        end

        # Built-in types always have a locale entry; host-defined codes (api.authorize_token_issuance) fall back to
        # the generic issuance-denied message unless the host app defines devise.api.error_response.<code>
        def message_for(error)
          key = "devise.api.error_response.#{error}"
          return I18n.t(key) if ERROR_TYPES.include?(error) || I18n.exists?(key)

          I18n.t('devise.api.error_response.token_issuance_denied')
        end

        # Locked/unconfirmed accounts get a specific message unless paranoid; otherwise the error's own message
        def account_state_description
          unless Devise.api.config.paranoid
            return [I18n.t('devise.api.error_response.lockable.locked')] if lockable_record? && record.access_locked?
            if confirmable_record? && !record.confirmed?
              return [I18n.t('devise.api.error_response.confirmable.unconfirmed')]
            end
          end

          [message_for(error)]
        end

        def unauthorized_status?
          UNAUTHORIZED_ERRORS.include?(error)
        end

        def bad_request_status?
          BAD_REQUEST_ERRORS.include?(error)
        end
      end
    end
  end
end
