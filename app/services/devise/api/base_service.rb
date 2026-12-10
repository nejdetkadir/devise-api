# frozen_string_literal: true

require 'dry/monads/all'
require 'dry-initializer'

module Devise
  module Api
    class BaseService
      # Constant lookup walks a class's ancestors, so services inheriting BaseService (including host-app
      # services in other namespaces) can keep writing `Types::Hash` without a global ::Types constant.
      Types = Devise::Api::Types

      extend Dry::Initializer

      include Dry::Monads
      include Dry::Monads::Do

      private

      # Success to proceed, or Failure(error:, status: :unauthorized) when api.authorize_token_issuance refuses
      def authorize_token_issuance(resource_owner, action, request)
        verdict = Devise.api.config.authorize_token_issuance.call(resource_owner, action, request)
        return Success(resource_owner) if verdict == true

        Failure(error: verdict.is_a?(Symbol) ? verdict : :token_issuance_denied, record: nil, status: :unauthorized)
      end
    end
  end
end
