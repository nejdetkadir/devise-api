# frozen_string_literal: true

FactoryBot.define do
  factory :user do
    email { Faker::Internet.email }
    password { Faker::Internet.password }
    # User is :confirmable and Devise's allow_unconfirmed_access_for defaults to 0, so an unconfirmed user is not
    # active for authentication (and gets no usable tokens). Confirm by default; opt into :unconfirmed explicitly.
    confirmed_at { Time.current }

    trait :unconfirmed do
      confirmed_at { nil }
    end
  end
end
