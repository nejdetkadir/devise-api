# frozen_string_literal: true

FactoryBot.define do
  factory :devise_api_token, class: 'Devise::Api::Token' do
    association :resource_owner, factory: :user
    # Assigned through the plaintext writers so the stored columns hold digests (api.hash_tokens) and the raw
    # values stay readable via #plaintext_access_token / #plaintext_refresh_token for building requests
    plaintext_access_token { SecureRandom.hex(32) }
    plaintext_refresh_token { SecureRandom.hex(32) }
    expires_in { 1.hour.to_i }

    trait :access_token_expired do
      created_at { 2.hours.ago }
    end

    trait :refresh_token_expired do
      created_at { 2.months.ago }
    end

    trait :revoked do
      revoked_at { 5.minutes.ago }
    end
  end
end
