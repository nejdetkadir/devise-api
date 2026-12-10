# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'api.authorize_token_issuance', type: :request do
  let(:user) { create(:user, password: 'pass123456') }
  let(:calls) { [] }

  around do |example|
    original = Devise.api.config.authorize_token_issuance
    example.run
  ensure
    Devise.api.config.authorize_token_issuance = original
  end

  def hook(&block)
    Devise.api.config.authorize_token_issuance = lambda { |owner, action, request|
      calls << [owner, action, request]
      block.call(owner, action, request)
    }
  end

  describe 'POST /users/tokens/sign_in (second-factor style gate)' do
    before do
      hook { |_owner, _action, request| request.params[:otp_attempt] == '123456' ? true : :otp_required }
    end

    it 'refuses with the host-defined code when the gate is not satisfied, after the password check' do
      post sign_in_user_tokens_path, params: { email: user.email, password: 'pass123456' }, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(parsed_body.error).to eq 'otp_required'
      expect(parsed_body.error_description).to eq([I18n.t('devise.api.error_response.token_issuance_denied')])
      expect(Devise::Api::Token.count).to eq(0)
      expect(calls.map { |owner, action, _| [owner, action] }).to eq([[user, :sign_in]])
      expect(calls.first.last).to be_a(ActionDispatch::Request)
    end

    it 'uses the host app translation for the code when defined' do
      I18n.backend.store_translations(:en, devise: { api: { error_response: { otp_required: 'Enter your code' } } })
      post sign_in_user_tokens_path, params: { email: user.email, password: 'pass123456' }, as: :json

      expect(parsed_body.error_description).to eq(['Enter your code'])
    ensure
      I18n.backend.reload!
    end

    it 'issues the token once the gate is satisfied' do
      post sign_in_user_tokens_path, params: { email: user.email, password: 'pass123456', otp_attempt: '123456' },
                                     as: :json

      expect(response).to have_http_status(:ok)
      expect(parsed_body.token).to be_present
    end

    it 'is not consulted when the password is wrong' do
      post sign_in_user_tokens_path, params: { email: user.email, password: 'wrong-password' }, as: :json

      expect(parsed_body.error).to eq 'invalid_authentication'
      expect(calls).to be_empty
    end
  end

  describe 'a false verdict' do
    before { hook { false } }

    it 'refuses with token_issuance_denied' do
      post sign_in_user_tokens_path, params: { email: user.email, password: 'pass123456' }, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(parsed_body.error).to eq 'token_issuance_denied'
    end
  end

  describe 'POST /users/tokens/refresh' do
    let!(:token) { create(:devise_api_token, resource_owner: user) }

    before { hook { |_owner, action, _request| action != :refresh } }

    it 'refuses to mint a new token' do
      expect do
        post refresh_user_tokens_path, headers: authentication_headers_for(user, token, :refresh_token), as: :json
      end.not_to change(Devise::Api::Token, :count)

      expect(response).to have_http_status(:unauthorized)
      expect(parsed_body.error).to eq 'token_issuance_denied'
    end

    context 'with rotation enabled' do
      around do |example|
        Devise.api.config.refresh_token.rotation_enabled = true
        example.run
      ensure
        Devise.api.config.refresh_token.rotation_enabled = false
      end

      it 'leaves the presented refresh token usable' do
        post refresh_user_tokens_path, headers: authentication_headers_for(user, token, :refresh_token), as: :json

        expect(token.reload).not_to be_revoked
      end
    end
  end

  describe 'POST /admin_users/tokens/sign_up (a model that is active right after sign up)' do
    it 'issues a token when the hook allows it (control)' do
      post sign_up_admin_user_tokens_path, params: attributes_for(:admin_user), as: :json

      expect(parsed_body.token).to be_present
    end

    it 'creates the account but issues no token when the hook refuses' do
      hook { |_owner, action, _request| action != :sign_up }
      post sign_up_admin_user_tokens_path, params: attributes_for(:admin_user), as: :json

      expect(response).to have_http_status(:created)
      expect(AdminUser.count).to eq(1)
      expect(Devise::Api::Token.count).to eq(0)
      expect(parsed_body.token).to be_nil
      expect(calls.map { |_, action, _| action }).to eq([:sign_up])
    end
  end
end
