# frozen_string_literal: true

module Devise
  module Api
    module ResourceOwnerService
      class SignUp < Devise::Api::BaseService
        option :params, type: Types::Hash
        option :resource_class, type: Types::Class
        option :request, optional: true

        # Success(token), or Success(resource_owner) without a token when the new owner is not yet active for
        # authentication (e.g. unconfirmed) and api.require_active_resource_owner is on — mirroring Devise, which
        # does not sign such users in after registration — or when api.authorize_token_issuance refuses.
        def call
          ActiveRecord::Base.transaction do
            resource_owner = yield create_resource_owner
            next Success(resource_owner) unless issue_token?(resource_owner)

            devise_api_token = yield call_create_devise_api_token_service(resource_owner)

            Success(devise_api_token)
          end
        end

        private

        def create_resource_owner
          resource_owner = resource_class.new(params)

          return Success(resource_owner) if resource_owner.save

          Failure(error: :resource_owner_create_error, record: resource_owner)
        end

        def issue_token?(resource_owner)
          active = !Devise.api.config.require_active_resource_owner || resource_owner.active_for_authentication?
          active && authorize_token_issuance(resource_owner, :sign_up, request).success?
        end

        def call_create_devise_api_token_service(resource_owner)
          Devise::Api::TokensService::Create.new(resource_owner: resource_owner).call
        end
      end
    end
  end
end
