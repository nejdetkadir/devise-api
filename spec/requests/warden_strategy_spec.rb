# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Opt-in Warden strategy (api.warden_strategy)', type: :request do
  let(:user) { create(:user) }
  let(:token) { user.create_devise_api_token! }
  let(:headers) { devise_api_auth_headers(user, token: token) }

  context 'when disabled (default)' do
    it 'leaves authenticate_user! unaware of access tokens' do
      get devise_helpers_path, headers: headers, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  context 'when enabled' do
    around do |example|
      Devise.api.config.warden_strategy = true
      example.run
    ensure
      Devise.api.config.warden_strategy = false
    end

    it 'authenticates authenticate_user! / current_user / user_signed_in? with the access token' do
      get devise_helpers_path, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)).to eq('user_id' => user.id, 'signed_in' => true)
    end

    it 'does not store the user in the session' do
      get devise_helpers_path, headers: headers, as: :json

      expect(session.to_h.keys.grep(/warden/)).to be_empty
    end

    it 'does not count API requests as sign ins (trackable)' do
      expect do
        2.times { get devise_helpers_path, headers: headers, as: :json }
      end.not_to(change { user.reload.sign_in_count })
    end

    it 'rejects tokens of another scope' do
      admin = create(:admin_user)
      admin_headers = devise_api_auth_headers(admin)

      get devise_helpers_path, headers: admin_headers, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(JSON.parse(response.body)['error']).to eq I18n.t('devise.api.error_response.invalid_token')
    end

    it 'rejects expired tokens with the devise-api message' do
      expired = create(:devise_api_token, :access_token_expired, resource_owner: user)

      get devise_helpers_path, headers: devise_api_auth_headers(user, token: expired), as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(JSON.parse(response.body)['error']).to eq I18n.t('devise.api.error_response.expired_token')
    end

    it 'rejects tokens of inactive owners' do
      token
      user.lock_access!(send_instructions: false)

      get devise_helpers_path, headers: headers, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    context 'with tokens accepted in params' do
      include_context 'with tokens accepted in params'

      it 'reads the token from the params too' do
        get devise_helpers_path(access_token: token.plaintext_access_token), as: :json

        expect(response).to have_http_status(:ok)
      end
    end

    it 'falls back to the normal Devise failure when no token is sent' do
      get devise_helpers_path, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
