# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Token owner state and scope', type: :request do
  let(:user) { create(:user) }
  let(:user_token) { create(:devise_api_token, resource_owner: user) }
  let(:admin_token) { create(:devise_api_token, resource_owner: create(:admin_user)) }

  def bearer(value)
    { 'Authorization' => "Bearer #{value}" }
  end

  describe 'inactive resource owners' do
    context 'when the owner is locked' do
      before do
        user_token
        user.lock_access!(send_instructions: false)
      end

      it 'rejects the access token on host endpoints with the locked description' do
        get home_path, headers: bearer(user_token.plaintext_access_token), as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(parsed_body.error).to eq 'inactive_resource_owner'
        expect(parsed_body.error_description).to eq([I18n.t('devise.api.error_response.lockable.locked')])
      end

      it 'rejects the access token on the info endpoint' do
        get info_user_tokens_path, headers: bearer(user_token.plaintext_access_token), as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(parsed_body.error).to eq 'inactive_resource_owner'
      end

      it 'refuses to refresh and mints no new token' do
        expect do
          post refresh_user_tokens_path, headers: bearer(user_token.plaintext_refresh_token), as: :json
        end.not_to change(Devise::Api::Token, :count)

        expect(response).to have_http_status(:unauthorized)
        expect(parsed_body.error).to eq 'inactive_resource_owner'
      end

      it 'still lets the owner revoke the token' do
        post revoke_user_tokens_path, headers: bearer(user_token.plaintext_access_token), as: :json

        expect(response).to have_http_status(:no_content)
        expect(user_token.reload).to be_revoked
      end

      context 'with paranoid mode' do
        around do |example|
          Devise.api.config.paranoid = true
          example.run
        ensure
          Devise.api.config.paranoid = false
        end

        it 'uses the generic description' do
          get home_path, headers: bearer(user_token.plaintext_access_token), as: :json

          expect(parsed_body.error_description)
            .to eq([I18n.t('devise.api.error_response.inactive_resource_owner')])
        end
      end

      context 'when require_active_resource_owner is disabled' do
        around do |example|
          Devise.api.config.require_active_resource_owner = false
          example.run
        ensure
          Devise.api.config.require_active_resource_owner = true
        end

        it 'keeps the pre-1.0 behavior (token works, refresh mints a new pair)' do
          get home_path, headers: bearer(user_token.plaintext_access_token), as: :json
          expect(response).to have_http_status(:ok)

          post refresh_user_tokens_path, headers: bearer(user_token.plaintext_refresh_token), as: :json
          expect(response).to have_http_status(:ok)
        end
      end
    end

    context 'when the owner is unconfirmed' do
      let(:user) { create(:user, :unconfirmed) }

      it 'rejects the access token with the unconfirmed description' do
        get home_path, headers: bearer(user_token.plaintext_access_token), as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(parsed_body.error).to eq 'inactive_resource_owner'
        expect(parsed_body.error_description)
          .to eq([I18n.t('devise.api.error_response.confirmable.unconfirmed')])
      end
    end

    context 'when the owner is inactive for a reason other than lock/confirmation' do
      before do
        allow_any_instance_of(User).to receive(:active_for_authentication?).and_return(false)
      end

      it 'rejects the access token with the generic description' do
        get home_path, headers: bearer(user_token.plaintext_access_token), as: :json

        expect(parsed_body.error).to eq 'inactive_resource_owner'
        expect(parsed_body.error_description)
          .to eq([I18n.t('devise.api.error_response.inactive_resource_owner')])
      end
    end
  end

  describe 'scope isolation on the token endpoints' do
    it 'rejects an access token of another scope on info' do
      get info_user_tokens_path, headers: bearer(admin_token.plaintext_access_token), as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(parsed_body.error).to eq 'invalid_token'
    end

    it 'rejects a refresh token of another scope and mints nothing' do
      admin_token
      expect do
        post refresh_user_tokens_path, headers: bearer(admin_token.plaintext_refresh_token), as: :json
      end.not_to change(Devise::Api::Token, :count)

      expect(response).to have_http_status(:bad_request)
      expect(parsed_body.error).to eq 'invalid_refresh_token'
    end

    it 'does not revoke a token of another scope' do
      post revoke_user_tokens_path, headers: bearer(admin_token.plaintext_access_token), as: :json

      expect(response).to have_http_status(:no_content)
      expect(admin_token.reload).not_to be_revoked
    end

    it 'accepts the token on its own scope' do
      get info_admin_user_tokens_path, headers: bearer(admin_token.plaintext_access_token), as: :json

      expect(response).to have_http_status(:ok)
    end
  end

  describe 'authenticate_devise_api_token! with a scope' do
    it 'accepts the matching scope' do
      get user_only_path, headers: bearer(user_token.plaintext_access_token), as: :json

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)).to eq('owner' => 'User')
    end

    it 'rejects tokens of another scope' do
      get user_only_path, headers: bearer(admin_token.plaintext_access_token), as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(parsed_body.error).to eq 'invalid_token'
    end

    it 'without a scope accepts any devise :api model (documented behavior)' do
      get home_path, headers: bearer(admin_token.plaintext_access_token), as: :json

      expect(response).to have_http_status(:ok)
    end
  end
end
