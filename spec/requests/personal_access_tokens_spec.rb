# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Personal access tokens', type: :request do
  let(:user) { create(:user) }

  describe '#create_devise_api_personal_token!' do
    it 'issues a named, non-refreshable token whose raw value is returned once' do
      token = user.create_devise_api_personal_token!(name: 'CI deploys', expires_in: 90.days)

      expect(token).to be_persisted.and be_personal
      expect(token.name).to eq 'CI deploys'
      expect(token.expires_in).to eq 90.days.to_i
      expect(token.refresh_token).to be_nil
      expect(Devise::Api::Token.find_by_access_token(token.plaintext_access_token)).to eq token
    end

    it 'can issue a token that never expires' do
      token = user.create_devise_api_personal_token!(name: 'Reporting integration')

      travel_to(10.years.from_now) { expect(token.reload).not_to be_expired }
    end

    it 'requires a name' do
      expect { user.create_devise_api_personal_token!(name: '') }.to raise_error(ActiveRecord::RecordInvalid, /Name/)
    end

    it 'is listed separately from session tokens' do
      session_token = user.create_devise_api_token!
      personal_token = user.create_devise_api_personal_token!(name: 'CLI')

      expect(user.access_tokens.personal).to contain_exactly(personal_token)
      expect(user.access_tokens.sessions).to contain_exactly(session_token)
    end
  end

  describe 'using a personal token' do
    let(:token) { user.create_devise_api_personal_token!(name: 'CLI', expires_in: 1.day) }
    let(:headers) { devise_api_auth_headers(user, token: token) }

    it 'authenticates like an access token' do
      get home_path, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
    end

    it 'expires after its lifetime' do
      auth = headers
      travel_to(2.days.from_now) { get home_path, headers: auth, as: :json }

      expect(parsed_body.error).to eq 'expired_token'
    end

    it 'cannot be refreshed' do
      post refresh_user_tokens_path, headers: headers, as: :json

      expect(response).to have_http_status(:bad_request)
      expect(parsed_body.error).to eq 'invalid_refresh_token'
    end

    it 'can be revoked' do
      post revoke_user_tokens_path, headers: headers, as: :json
      get home_path, headers: headers, as: :json

      expect(parsed_body.error).to eq 'revoked_token'
    end

    it 'records when it was last used, at most every few minutes' do
      freeze_time do
        get home_path, headers: headers, as: :json
        expect(token.reload.last_used_at).to eq Time.current

        travel 1.minute
        get home_path, headers: headers, as: :json
        expect(token.reload.last_used_at).to eq 1.minute.ago

        travel Devise::Api::PersonalTokens::LAST_USED_RESOLUTION
        get home_path, headers: headers, as: :json
        expect(token.reload.last_used_at).to eq Time.current
      end
    end

    it 'does not track use of session tokens' do
      session_token = user.create_devise_api_token!
      get home_path, headers: devise_api_auth_headers(user, token: session_token), as: :json

      expect(session_token.reload.last_used_at).to be_nil
    end

    it 'is rejected once the owner is locked' do
      token
      user.lock_access!(send_instructions: false)
      get home_path, headers: headers, as: :json

      expect(parsed_body.error).to eq 'inactive_resource_owner'
    end
  end

  describe 'pruning' do
    it 'never deletes personal tokens that do not expire, and deletes expired ones' do
      forever = user.create_devise_api_personal_token!(name: 'forever')
      expired = user.create_devise_api_personal_token!(name: 'old', expires_in: 1.day)
      expired.update_columns(created_at: 2.days.ago)

      expect(Devise::Api::Token.prune!).to eq 1
      expect(Devise::Api::Token.all).to contain_exactly(forever)
    end
  end
end
