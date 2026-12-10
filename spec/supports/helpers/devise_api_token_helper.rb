# frozen_string_literal: true

require 'devise/api/test_helpers'

RSpec.configuration.include Devise::Api::TestHelpers, type: :request

# Suite shorthand over the public Devise::Api::TestHelpers (kept so specs can pass factory-built tokens)
module DeviseApiTokenHelper
  def authentication_headers_for(resource_owner, token = nil, token_type = :access_token)
    token ||= FactoryBot.create(:devise_api_token, resource_owner: resource_owner)
    devise_api_auth_headers(resource_owner, token: token, token_type: token_type)
  end
end

RSpec.configuration.include DeviseApiTokenHelper, type: :request
