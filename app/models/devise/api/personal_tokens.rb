# frozen_string_literal: true

module Devise
  module Api
    # Personal access tokens: named, long-lived, non-refreshable tokens for scripts, CLIs and integrations, stored
    # in the same table (kind: 'personal'), so lookup, hashing, scope, active-owner and revocation rules all apply.
    # Issue with `resource_owner.create_devise_api_personal_token!(name:, expires_in:)`.
    module PersonalTokens
      extend ActiveSupport::Concern

      KINDS = %w[session personal].freeze
      # last_used_at is written at most this often per token, so tracking does not add a write to every request
      LAST_USED_RESOLUTION = 5.minutes

      included do
        validates :kind, inclusion: { in: KINDS }
        validates :name, presence: true, if: :personal?

        scope :personal, -> { where(kind: 'personal') }
        scope :sessions, -> { where(kind: 'session') }
      end

      def personal?
        kind == 'personal'
      end

      def record_use!(now = Time.current)
        return unless personal?
        return if last_used_at && last_used_at > now - LAST_USED_RESOLUTION

        update_column(:last_used_at, now)
      end
    end
  end
end
