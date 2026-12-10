# frozen_string_literal: true

module Devise
  module Api
    # JSON account confirmation for :confirmable models (api.confirmation.enabled). Mirrors
    # Devise::ConfirmationsController: create (re)sends the instructions, update confirms with the emailed token.
    # Like Devise, confirming does not sign the user in — they sign in afterwards.
    class ConfirmationsController < Devise.api.config.base_controller.constantize
      include Devise::Api::TokenParams
      include Devise::Api::RendersResponses

      wrap_parameters false
      skip_before_action :verify_authenticity_token, raise: false

      respond_to :json

      # POST /<scope>/tokens/confirmation
      def create
        resource = resource_class.send_confirmation_instructions(
          nested_resource_params.permit(*resource_class.confirmation_keys).to_h
        )
        return head :accepted if ::Devise.paranoid || Devise.api.config.paranoid || resource.errors.empty?

        render_error_response(error: :confirmation_error, record: resource)
      end

      # PUT /<scope>/tokens/confirmation
      def update
        resource = resource_class.confirm_by_token(nested_resource_params[:confirmation_token])
        return render_error_response(error: :confirmation_error, record: resource) if resource.errors.any?

        render_token_response(nil, action: :info, resource_owner: resource)
      end
    end
  end
end
