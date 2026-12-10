# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'JSON password reset and confirmation endpoints', type: :request do
  before(:all) do
    Devise.api.config.password_reset.enabled = true
    Devise.api.config.confirmation.enabled = true
    Rails.application.reload_routes!
  end

  after(:all) do
    Devise.api.config.password_reset.enabled = false
    Devise.api.config.confirmation.enabled = false
    Rails.application.reload_routes!
  end

  before { ActionMailer::Base.deliveries.clear }

  let(:user) { create(:user, password: 'old-password') }

  describe 'routes' do
    it 'are only drawn for scopes whose model has the Devise module' do
      expect(user_password_reset_path).to eq '/users/tokens/password_reset'
      expect(user_api_confirmation_path).to eq '/users/tokens/confirmation'
      expect(Rails.application.routes.url_helpers).not_to respond_to(:admin_user_password_reset_path)
    end
  end

  describe 'POST /users/tokens/password_reset' do
    it 'sends the reset instructions' do
      post user_password_reset_path, params: { email: user.email }, as: :json

      expect(response).to have_http_status(:accepted)
      expect(ActionMailer::Base.deliveries.map(&:to)).to eq [[user.email]]
    end

    it 'reports an unknown email when not paranoid' do
      post user_password_reset_path, params: { email: 'nobody@example.com' }, as: :json

      expect(response).to have_http_status(422)
      expect(parsed_body.error).to eq 'password_reset_error'
      expect(parsed_body.error_description.first).to match(/not found/)
    end

    context 'when paranoid' do
      around do |example|
        Devise.api.config.paranoid = true
        example.run
      ensure
        Devise.api.config.paranoid = false
      end

      it 'answers the same for unknown emails' do
        post user_password_reset_path, params: { email: 'nobody@example.com' }, as: :json

        expect(response).to have_http_status(:accepted)
      end
    end
  end

  describe 'PUT /users/tokens/password_reset' do
    let!(:reset_token) { user.send_reset_password_instructions }
    let!(:existing_session) { user.create_devise_api_token! }
    let!(:personal_token) { user.create_devise_api_personal_token!(name: 'CLI') }
    let(:params) do
      { reset_password_token: reset_token, password: 'new-password', password_confirmation: 'new-password' }
    end

    it 'resets the password and returns a fresh token pair' do
      put user_password_reset_path, params: params, as: :json

      expect(response).to have_http_status(:ok)
      expect(parsed_body.token).to be_present
      expect(user.reload.valid_password?('new-password')).to be true
    end

    it 'signs out every existing session but keeps personal access tokens' do
      put user_password_reset_path, params: params, as: :json

      expect(existing_session.reload).to be_revoked
      expect(personal_token.reload).not_to be_revoked
    end

    it 'unlocks an account locked by failed attempts (like Devise)' do
      user.lock_access!(send_instructions: false)
      put user_password_reset_path, params: params, as: :json

      expect(user.reload).not_to be_access_locked
    end

    it 'leaves the lock alone when unlocking by email is disabled' do
      user.lock_access!(send_instructions: false)
      allow_any_instance_of(User).to receive(:unlock_strategy_enabled?).and_call_original
      allow_any_instance_of(User).to receive(:unlock_strategy_enabled?).with(:email).and_return(false)
      put user_password_reset_path, params: params, as: :json

      expect(user.reload).to be_access_locked
    end

    it 'reports a token that cannot be created after the reset' do
      allow(Devise.api.config.access_token).to receive(:expires_in).and_return(nil)
      put user_password_reset_path, params: params, as: :json

      expect(response).to have_http_status(422)
      expect(parsed_body.error).to eq 'devise_api_token_create_error'
    end

    it 'rejects an invalid reset token' do
      put user_password_reset_path, params: params.merge(reset_password_token: 'nope'), as: :json

      expect(response).to have_http_status(422)
      expect(parsed_body.error).to eq 'password_reset_error'
      expect(existing_session.reload).not_to be_revoked
    end

    it 'returns no token when Devise.sign_in_after_reset_password is off' do
      allow(Devise).to receive(:sign_in_after_reset_password).and_return(false)
      put user_password_reset_path, params: params, as: :json

      expect(response).to have_http_status(:no_content)
    end

    it 'returns no token when the issuance gate refuses' do
      allow(Devise.api.config).to receive(:authorize_token_issuance).and_return(lambda { |_owner, action, _req|
        action != :password_reset
      })
      put user_password_reset_path, params: params, as: :json

      expect(response).to have_http_status(:no_content)
      expect(user.reload.valid_password?('new-password')).to be true
    end
  end

  describe 'POST /users/tokens/confirmation' do
    let(:user) { create(:user, :unconfirmed) }

    before do
      user # creating a confirmable user already sends one email
      ActionMailer::Base.deliveries.clear
    end

    it 'resends the confirmation instructions' do
      post user_api_confirmation_path, params: { email: user.email }, as: :json

      expect(response).to have_http_status(:accepted)
      expect(ActionMailer::Base.deliveries.map(&:to)).to eq [[user.email]]
    end

    it 'reports an already confirmed account when not paranoid' do
      post user_api_confirmation_path, params: { email: create(:user).email }, as: :json

      expect(response).to have_http_status(422)
      expect(parsed_body.error).to eq 'confirmation_error'
    end
  end

  describe 'PUT /users/tokens/confirmation' do
    let(:user) { create(:user, :unconfirmed) }

    it 'confirms the account with the emailed token and returns the resource owner' do
      raw_token = user.tap(&:send_confirmation_instructions).instance_variable_get(:@raw_confirmation_token)
      put user_api_confirmation_path, params: { confirmation_token: raw_token }, as: :json

      expect(response).to have_http_status(:ok)
      expect(parsed_body.id).to eq user.id
      expect(user.reload).to be_confirmed
    end

    it 'rejects an invalid token' do
      put user_api_confirmation_path, params: { confirmation_token: 'nope' }, as: :json

      expect(response).to have_http_status(422)
      expect(parsed_body.error).to eq 'confirmation_error'
    end
  end
end
