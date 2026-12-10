# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Devise::Api::TestHelpers, type: :request do
  let(:user) { create(:user, password: 'pass123456') }

  describe '#devise_api_auth_headers' do
    it 'issues a token and authenticates a request with it' do
      get home_path, headers: devise_api_auth_headers(user), as: :json

      expect(response).to have_http_status(:ok)
      expect(Devise::Api::Token.where(resource_owner: user).count).to eq 1
    end

    it 'builds refresh headers for an issued token' do
      token = user.create_devise_api_token!

      post refresh_user_tokens_path, headers: devise_api_auth_headers(user, token: token, token_type: :refresh_token),
                                     as: :json

      expect(response).to have_http_status(:ok)
    end

    it 'follows the configured header name and scheme' do
      allow(Devise.api.config.authorization).to receive_messages(key: 'X-Api-Token', scheme: 'Token')

      expect(devise_api_auth_headers(user).keys).to eq ['X-Api-Token']
      expect(devise_api_auth_headers(user).values.first).to start_with('Token ')
    end

    it 'explains when the raw token is no longer known' do
      reloaded = Devise::Api::Token.find(user.create_devise_api_token!.id)

      expect { devise_api_auth_headers(user, token: reloaded) }.to raise_error(ArgumentError, /raw access_token/)
    end
  end
end
