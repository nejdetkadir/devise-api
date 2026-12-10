# frozen_string_literal: true

module Devise
  module Api
    module Responses
      # Lockable/confirmable metadata blocks for ErrorResponse (`lockable:` / `confirmable:` keys). Expects
      # `record`, `resource_class` and the `invalid_authentication_error?` predicate from the including class.
      module AccountStateDetails
        private

        def devise_lockable_info
          return nil unless verbose_account_state? && lockable_record? && invalid_authentication_error?

          unlock_at = record.access_locked? ? record.locked_at + ::Devise.unlock_in : nil

          {
            locked: record.access_locked?,
            max_attempts: ::Devise.maximum_attempts,
            failed_attempts: record.failed_attempts,
            # Deprecated misspelling kept for backward compatibility; will be removed in the next major release
            failed_attemps: record.failed_attempts,
            locked_at: record.locked_at,
            unlock_at: unlock_at
          }.compact
        end

        def devise_confirmable_info
          return nil unless verbose_account_state? && confirmable_record? && invalid_authentication_error?

          {
            confirmed: record.confirmed?,
            confirmation_sent_at: record.confirmed? ? nil : record.confirmation_sent_at
          }.compact
        end

        def lockable_record?
          record.present? && resource_class.present? && resource_class.supported_devise_modules.lockable?
        end

        def confirmable_record?
          record.present? && resource_class.present? && resource_class.supported_devise_modules.confirmable?
        end

        def verbose_account_state?
          !Devise.api.config.paranoid && Devise.api.config.error_response.verbose_account_state
        end
      end
    end
  end
end
