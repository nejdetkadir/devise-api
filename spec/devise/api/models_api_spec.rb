# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Devise::Models::Api do
  describe '#create_devise_api_token!' do
    let(:user) { create(:user) }

    it 'returns a persisted token whose raw values are available once' do
      token = user.create_devise_api_token!

      expect(token).to be_persisted
      expect(token.resource_owner).to eq user
      expect(Devise::Api::Token.find_by_access_token(token.plaintext_access_token)).to eq token
      expect(Devise::Api::Token.find_by_refresh_token(token.plaintext_refresh_token)).to eq token
    end

    it 'is trusted server-side issuance: the issuance gate and the active check are not consulted' do
      allow(Devise.api.config).to receive(:authorize_token_issuance).and_return(proc { false })
      user.lock_access!(send_instructions: false)

      expect(user.create_devise_api_token!).to be_persisted
    end

    it 'raises ActiveRecord::RecordInvalid when the token cannot be saved' do
      allow(Devise.api.config.access_token).to receive(:expires_in).and_return(nil)

      expect { user.create_devise_api_token! }.to raise_error(ActiveRecord::RecordInvalid, /Expires in/)
    end
  end
end
