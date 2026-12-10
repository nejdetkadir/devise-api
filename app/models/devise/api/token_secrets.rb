# frozen_string_literal: true

require 'openssl'

module Devise
  module Api
    # With api.hash_tokens (default) the access_token / refresh_token / previous_refresh_token columns hold SHA-256
    # digests. Raw values are only known in memory right after issuance (plaintext_* readers) — look tokens up with
    # find_by_access_token / find_by_refresh_token, never by the raw value.
    module TokenSecrets
      extend ActiveSupport::Concern

      class_methods do
        def token_digest(raw)
          return raw if raw.nil? || !Devise.api.config.hash_tokens

          OpenSSL::Digest::SHA256.hexdigest(raw)
        end

        def find_by_access_token(raw)
          find_by(access_token: token_digest(raw)) if raw.present?
        end

        def find_by_refresh_token(raw)
          find_by(refresh_token: token_digest(raw)) if raw.present?
        end
      end

      def plaintext_access_token=(raw)
        @plaintext_access_token = raw
        self.access_token = self.class.token_digest(raw)
      end

      def plaintext_refresh_token=(raw)
        @plaintext_refresh_token = raw
        self.refresh_token = self.class.token_digest(raw)
      end

      # The raw access token: set right after issuance, or the stored value when hashing is disabled
      def plaintext_access_token
        @plaintext_access_token || (Devise.api.config.hash_tokens ? nil : access_token)
      end

      def plaintext_refresh_token
        @plaintext_refresh_token || (Devise.api.config.hash_tokens ? nil : refresh_token)
      end
    end
  end
end
