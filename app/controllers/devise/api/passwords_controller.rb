# frozen_string_literal: true

module Devise
  module Api
    # JSON password reset for :recoverable models (api.password_reset.enabled). Mirrors Devise::PasswordsController:
    # create sends the reset instructions, update resets with the emailed token and — when Devise's
    # sign_in_after_reset_password is on and the owner is active — returns a fresh token pair. A successful reset
    # revokes the owner's existing session tokens (personal access tokens are kept).
    class PasswordsController < Devise.api.config.base_controller.constantize
      include Devise::Api::TokenParams
      include Devise::Api::RendersResponses

      wrap_parameters false
      skip_before_action :verify_authenticity_token, raise: false

      respond_to :json

      # POST /<scope>/tokens/password_reset
      def create
        resource = resource_class.send_reset_password_instructions(reset_request_params)
        return head :accepted if paranoid? || resource.errors.empty?

        render_error_response(error: :password_reset_error, record: resource)
      end

      # PUT /<scope>/tokens/password_reset
      def update
        resource = resource_class.reset_password_by_token(reset_params)
        return render_error_response(error: :password_reset_error, record: resource) if resource.errors.any?

        resource.unlock_access! if unlockable?(resource)
        resource.access_tokens.sessions.where(revoked_at: nil).update_all(revoked_at: Time.current)
        render_after_reset(resource)
      end

      private

      def render_after_reset(resource)
        return head :no_content unless issue_token_after_reset?(resource)

        result = Devise::Api::TokensService::Create.new(resource_owner: resource).call
        return render_error_response(**result.failure) if result.failure?

        render_token_response(result.success, action: :sign_in)
      end

      def issue_token_after_reset?(resource)
        ::Devise.sign_in_after_reset_password &&
          devise_api_resource_owner_active?(resource) &&
          Devise.api.config.authorize_token_issuance.call(resource, :password_reset, request) == true
      end

      def reset_request_params
        nested_resource_params.permit(*resource_class.reset_password_keys).to_h
      end

      def reset_params
        nested_resource_params.permit(:reset_password_token, :password, :password_confirmation).to_h
      end

      def paranoid?
        ::Devise.paranoid || Devise.api.config.paranoid
      end

      def unlockable?(resource)
        resource.respond_to?(:unlock_access!) && resource.respond_to?(:unlock_strategy_enabled?) &&
          resource.unlock_strategy_enabled?(:email)
      end
    end
  end
end
