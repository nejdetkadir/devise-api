# frozen_string_literal: true

module Devise
  module Api
    # Strong parameters for TokensController. Override sign_up_params / sign_in_params in a TokensController
    # subclass to take full control.
    module TokenParams
      extend ActiveSupport::Concern

      private

      # Permitted through Devise's parameter sanitizer, so `devise_parameter_sanitizer.permit(:sign_up, keys: [...])`
      # (and custom sanitizer classes) apply, plus `api.sign_up.extra_fields`
      def sign_up_params
        extra_fields = nested_resource_params.permit(*Devise.api.config.sign_up.extra_fields).to_h
        devise_parameter_sanitizer.sanitize(:sign_up).merge(extra_fields)
      end

      def sign_in_params
        nested_resource_params
        devise_parameter_sanitizer.sanitize(:sign_in)
      end

      # Devise's sanitizer reads params[<scope>] (e.g. params[:user]); this API also accepts credentials at the top
      # level, so nest those under the scope first. The sanitizer holds the same params object, so it sees the change.
      def nested_resource_params
        unless params[resource_name].respond_to?(:permit)
          params[resource_name] = params.except(:controller, :action, :format, resource_name).to_unsafe_h
        end

        params[resource_name]
      end
    end
  end
end
