# frozen_string_literal: true

module Devise
  module Api
    # JSON rendering shared by devise-api's controllers
    module RendersResponses
      extend ActiveSupport::Concern

      private

      def render_token_response(token, action:, **options)
        token_response = Devise::Api::Responses::TokenResponse.new(request, token: token, action: action, **options)

        render json: token_response.body, status: token_response.status
      end

      def render_error_response(**failure)
        error_response = Devise::Api::Responses::ErrorResponse.new(request, resource_class: resource_class, **failure)

        render json: error_response.body, status: error_response.status
      end
    end
  end
end
