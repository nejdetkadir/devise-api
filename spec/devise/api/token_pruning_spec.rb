# frozen_string_literal: true

require 'spec_helper'
require 'rake'

RSpec.describe Devise::Api::TokenPruning do
  let(:user) { create(:user) }
  let(:now) { Time.current }

  def token(created_at:, **attributes)
    create(:devise_api_token, resource_owner: user, created_at: created_at, **attributes)
  end

  describe '.prune!' do
    let!(:active) { token(created_at: 1.minute.ago, refresh_token_expires_in: 1.week.to_i) }
    let!(:refreshable) { token(created_at: 2.days.ago, refresh_token_expires_in: 1.week.to_i) }
    let!(:revoked_but_refreshable) do
      token(created_at: 2.days.ago, refresh_token_expires_in: 1.week.to_i, revoked_at: 1.day.ago)
    end
    let!(:legacy_without_snapshot) { token(created_at: 3.days.ago, refresh_token_expires_in: nil) }

    before do
      token(created_at: 2.weeks.ago, refresh_token_expires_in: 1.week.to_i) # both lifetimes passed
      token(created_at: 2.weeks.ago, refresh_token_expires_in: 1.week.to_i, revoked_at: 10.days.ago)
      token(created_at: 3.days.ago, refresh_token_expires_in: 1.day.to_i) # short snapshot beats the config
      token(created_at: 2.weeks.ago, refresh_token_expires_in: nil) # pre-1.0 row: config lifetime (1 week)
    end

    it 'deletes only rows whose access and refresh tokens have both expired, and returns the count' do
      expect(Devise::Api::Token.prune!(now: now)).to eq 4

      expect(Devise::Api::Token.all).to contain_exactly(active, refreshable, revoked_but_refreshable,
                                                        legacy_without_snapshot)
    end

    it 'keeps revoked rows until their refresh lifetime passes (reuse detection needs them)' do
      Devise::Api::Token.prune!(now: now)

      expect(Devise::Api::Token.exists?(revoked_but_refreshable.id)).to be true
    end

    it 'deletes nothing on a second run' do
      Devise::Api::Token.prune!(now: now)

      expect(Devise::Api::Token.prune!(now: now)).to eq 0
    end

    it 'works in batches' do
      expect(Devise::Api::Token.prune!(now: now, batch_size: 1)).to eq 4
    end
  end

  describe 'rows without a refresh token' do
    let!(:live_access_only) { token(created_at: 1.minute.ago, refresh_token_expires_in: nil) }

    around do |example|
      Devise.api.config.refresh_token.enabled = false
      example.run
    ensure
      Devise.api.config.refresh_token.enabled = true
    end

    before do
      live_access_only.update_columns(refresh_token: nil)
      token(created_at: 2.hours.ago, refresh_token_expires_in: nil).update_columns(refresh_token: nil)
    end

    it 'are dead once the access token expires' do
      expect(Devise::Api::Token.prune!(now: now)).to eq 1
      expect(Devise::Api::Token.all).to contain_exactly(live_access_only)
    end
  end

  describe 'owners with infinite lifetimes' do
    let!(:old_token) { token(created_at: 1.year.ago, refresh_token_expires_in: 1.week.to_i) }

    it 'are never pruned' do
      allow(Devise.api.config.refresh_token).to receive(:expires_in_infinite).and_return(->(owner) { owner == user })

      expect(Devise::Api::Token.prune!(now: now)).to eq 0
      expect(Devise::Api::Token.exists?(old_token.id)).to be true
    end
  end

  describe 'rake devise_api:tokens:prune' do
    before do
      Rails.application.load_tasks unless Rake::Task.task_defined?('devise_api:tokens:prune')
      token(created_at: 2.weeks.ago, refresh_token_expires_in: 1.week.to_i)
    end

    after { Rake::Task['devise_api:tokens:prune'].reenable }

    it 'prunes and reports' do
      expect { Rake::Task['devise_api:tokens:prune'].invoke }
        .to output(/pruned 1 expired token rows/).to_stdout
        .and change(Devise::Api::Token, :count).by(-1)
    end
  end
end
