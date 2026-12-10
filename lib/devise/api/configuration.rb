# frozen_string_literal: true

require 'dry-configurable'

module Devise
  module Api
    class Configuration
      include Dry::Configurable

      setting :access_token, reader: true do
        setting :expires_in, default: 1.hour, reader: true
        setting :expires_in_infinite, default: proc { |_resource_owner| false }, reader: true
        setting :generator, default: proc { |_resource_owner| ::Devise.friendly_token(60) }, reader: true
      end

      setting :refresh_token, reader: true do
        setting :enabled, default: true, reader: true
        setting :expires_in, default: 1.week, reader: true
        setting :generator, default: proc { |_resource_owner| ::Devise.friendly_token(60) }, reader: true
        setting :expires_in_infinite, default: proc { |_resource_owner| false }, reader: true
        setting :rotation_enabled, default: true, reader: true
      end

      setting :sign_up, reader: true do
        setting :enabled, default: true, reader: true
        setting :extra_fields, default: [], reader: true
      end

      # Shapes the `resource_owner` object in sign in / sign up / refresh / info responses:
      # ->(resource_owner, request) { { id: resource_owner.id, roles: resource_owner.roles.pluck(:name) } }.
      # nil (default) renders id, email, created_at, updated_at plus sign_up.extra_fields.
      setting :resource_owner_serializer, default: nil, reader: true

      # JSON endpoints for Devise :recoverable / :confirmable models, drawn under /<scope>/tokens (opt-in)
      setting :password_reset, reader: true do
        setting :enabled, default: false, reader: true
      end

      setting :confirmation, reader: true do
        setting :enabled, default: false, reader: true
      end

      setting :authorization, reader: true do
        setting :key, default: 'Authorization', reader: true
        setting :scheme, default: 'Bearer', reader: true
        setting :location, default: :header, reader: true # :header, :params or :both (URLs leak into logs)
        setting :params_key, default: 'access_token', reader: true
      end

      setting :error_response, reader: true do
        setting :verbose_account_state, default: true, reader: true
      end

      setting :paranoid, default: false, reader: true

      # Store SHA-256 digests of access/refresh tokens instead of the raw values (raw tokens are only returned once,
      # at issuance). Existing installs must hash their stored rows first: `rails g devise_api:upgrade`.
      setting :hash_tokens, default: true, reader: true

      # Only issue and accept tokens for resource owners Devise considers active (`active_for_authentication?`:
      # not locked, confirmed or within `allow_unconfirmed_access_for`, plus any host override). Set to false to
      # restore the pre-1.0 behavior where tokens kept working for locked/unconfirmed owners.
      setting :require_active_resource_owner, default: true, reader: true

      # Last word before a token is issued on sign in, sign up and refresh (e.g. a pending second factor).
      # Return true to issue; false/nil to refuse with `token_issuance_denied`; a Symbol to refuse with that error
      # code (description from `devise.api.error_response.<symbol>` when defined). `request` is nil when a service
      # is called outside a controller.
      setting :authorize_token_issuance, default: proc { |_resource_owner, _action, _request| true }, reader: true

      # Let Devise's helpers (authenticate_user!, current_user, user_signed_in?) authenticate requests with an
      # access token, via a Warden strategy that never touches the session. Off by default.
      setting :warden_strategy, default: false, reader: true

      setting :base_token_model, default: 'Devise::Api::Token', reader: true
      setting :base_controller, default: '::DeviseController', reader: true

      setting :after_successful_sign_in, default: proc { |_resource_owner, _token, _request| }, reader: true
      setting :after_successful_sign_up, default: proc { |_resource_owner, _token, _request| }, reader: true
      setting :after_successful_refresh, default: proc { |_resource_owner, _token, _request| }, reader: true
      setting :after_successful_revoke, default: proc { |_resource_owner, _token, _request| }, reader: true

      setting :before_sign_in, default: proc { |_params, _request, _resource_class| }, reader: true
      setting :before_sign_up, default: proc { |_params, _request, _resource_class| }, reader: true
      setting :before_refresh, default: proc { |_token, _request| }, reader: true
      setting :before_revoke, default: proc { |_token, _request| }, reader: true
    end
  end
end
