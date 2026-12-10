# frozen_string_literal: true

require 'spec_helper'

# The dummy ApplicationController permits :name for sign up via devise_parameter_sanitizer (issues #10, #32, #52)
RSpec.describe 'Devise parameter sanitizer support', type: :request do
  describe 'POST /users/tokens/sign_up' do
    let(:params) { { email: 'jane@example.com', password: 'pass123456', name: 'Jane', failed_attempts: 3 } }

    it 'saves attributes permitted with devise_parameter_sanitizer.permit(:sign_up, keys: [...])' do
      post sign_up_user_tokens_path, params: params, as: :json

      expect(response).to have_http_status(:created)
      expect(User.last.name).to eq 'Jane'
    end

    it 'still drops attributes nobody permitted' do
      post sign_up_user_tokens_path, params: params, as: :json

      expect(User.last.failed_attempts).to eq 0
    end

    it 'accepts the attributes nested under the scope, like Devise forms send them' do
      post sign_up_user_tokens_path, params: { user: params }, as: :json

      expect(response).to have_http_status(:created)
      expect(User.last).to have_attributes(email: 'jane@example.com', name: 'Jane')
    end
  end

  describe 'POST /users/tokens/sign_in' do
    let(:user) { create(:user, password: 'pass123456') }

    it 'accepts nested credentials' do
      post sign_in_user_tokens_path, params: { user: { email: user.email, password: 'pass123456' } }, as: :json

      expect(response).to have_http_status(:ok)
      expect(parsed_body.token).to be_present
    end

    it 'uses keys permitted for sign in (e.g. an extra login attribute)' do
      allow(User).to receive(:authentication_keys).and_return([:name])
      user.update!(name: 'jane')

      post sign_in_user_tokens_path, params: { name: 'jane', password: 'pass123456' }, as: :json

      expect(response).to have_http_status(:ok)
    end
  end
end
