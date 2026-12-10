# frozen_string_literal: true

module ActionDispatch
  module Routing
    class Mapper
      protected

      def devise_api(mapping, controllers)
        controller = controllers.fetch(:tokens, 'devise/api/tokens')
        path = mapping.path_names.fetch(:tokens, 'tokens')
        devise_api_account_routes(mapping, controllers, path)

        resource :tokens, only: [], controller: controller, path: path do
          collection do
            post :revoke, as: :revoke
            post :refresh, as: :refresh
            post :sign_up, as: :sign_up
            post :sign_in, as: :sign_in
            get :info, as: :info
          end
        end
      end

      # Opt-in JSON password reset / confirmation endpoints for scopes whose model has the Devise module
      def devise_api_account_routes(mapping, controllers, path)
        if mapping.modules.include?(:recoverable) && Devise.api.config.password_reset.enabled
          resource :password_reset, only: %i[create update], path: "#{path}/password_reset",
                                    controller: controllers.fetch(:api_passwords, 'devise/api/passwords')
        end
        return unless mapping.modules.include?(:confirmable) && Devise.api.config.confirmation.enabled

        resource :confirmation, only: %i[create update], path: "#{path}/confirmation", as: :api_confirmation,
                                controller: controllers.fetch(:api_confirmations, 'devise/api/confirmations')
      end
    end
  end
end
