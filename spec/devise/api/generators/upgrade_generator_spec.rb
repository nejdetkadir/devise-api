# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe Devise::Api::Generators::UpgradeGenerator do
  let(:destination) { Dir.mktmpdir }
  let(:migration_path) { Dir.glob(File.join(destination, 'db/migrate/*_hash_devise_api_tokens.rb')).first }

  before do
    described_class.start(['--quiet'], destination_root: destination)
  end

  after do
    FileUtils.remove_entry(destination)
  end

  it 'creates the token hashing migration for the current Active Record version' do
    migration_version = "[#{ActiveRecord::VERSION::MAJOR}.#{ActiveRecord::VERSION::MINOR}]"

    expect(migration_path).to be_present
    expect(File.read(migration_path)).to include("class HashDeviseApiTokens < ActiveRecord::Migration#{migration_version}")
  end

  it 'creates the refresh token lifetime snapshot migration' do
    path = Dir.glob(File.join(destination, 'db/migrate/*_add_refresh_token_expires_in_to_devise_api_tokens.rb')).first

    expect(File.read(path)).to include('add_column :devise_api_tokens, :refresh_token_expires_in, :integer, null: true')
  end

  it 'creates the personal access token migration' do
    path = Dir.glob(File.join(destination, 'db/migrate/*_add_personal_access_tokens_to_devise_api_tokens.rb')).first

    expect(File.read(path)).to include("add_column :devise_api_tokens, :kind, :string, null: false, default: 'session'")
    expect(File.read(path)).to include('change_column_null :devise_api_tokens, :expires_in, true')
  end

  describe 'running the hashing migration on rows stored by devise-api 0.x' do
    let(:user) { create(:user) }
    let(:legacy_rows) do
      # 0.x stored raw tokens: build the rows with hashing off, as an old install would have
      Devise.api.config.hash_tokens = false
      root = create(:devise_api_token, resource_owner: user)
      child = create(:devise_api_token, resource_owner: user, previous_refresh_token: root.refresh_token)
      [root, child]
    ensure
      Devise.api.config.hash_tokens = true
    end

    before do
      legacy_rows
      load migration_path
      ActiveRecord::Migration.suppress_messages { HashDeviseApiTokens.new.migrate(:up) }
    end

    after do
      Object.send(:remove_const, :HashDeviseApiTokens)
    end

    it 'keeps every existing session valid: raw tokens still resolve after the upgrade' do
      root, child = legacy_rows

      expect(Devise::Api::Token.find_by_access_token(root.plaintext_access_token)).to eq(root)
      expect(Devise::Api::Token.find_by_refresh_token(child.plaintext_refresh_token)).to eq(child)
    end

    it 'leaves no raw token in the table' do
      raw_values = legacy_rows.flat_map { |t| [t.plaintext_access_token, t.plaintext_refresh_token] }
      stored = Devise::Api::Token.pluck(:access_token, :refresh_token, :previous_refresh_token).flatten.compact

      expect(stored & raw_values).to be_empty
    end

    it 'keeps refresh chains linked' do
      root, child = legacy_rows

      expect(child.reload.previous_refresh).to eq(root.reload)
    end

    it 'changes no row when it is interrupted, so it can be run again safely' do
      stored = -> { Devise::Api::Token.order(:id).pluck(:access_token, :refresh_token, :previous_refresh_token) }
      before_interruption = stored.call
      digests = 0
      allow(OpenSSL::Digest::SHA256).to receive(:hexdigest).and_wrap_original do |original, value|
        raise 'interrupted' if (digests += 1) > 3 # the first row is already updated

        original.call(value)
      end

      expect do
        ActiveRecord::Migration.suppress_messages { HashDeviseApiTokens.new.migrate(:up) }
      end.to raise_error('interrupted')
      expect(stored.call).to eq(before_interruption)
    end

    it 'is irreversible' do
      expect do
        ActiveRecord::Migration.suppress_messages { HashDeviseApiTokens.new.migrate(:down) }
      end.to raise_error(ActiveRecord::IrreversibleMigration)
    end
  end
end
