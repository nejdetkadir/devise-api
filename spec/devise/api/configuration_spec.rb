# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Devise::Api::Configuration do
  let(:config) { described_class.new }

  it 'extens from dry-configurable' do
    expect(described_class).to be < Dry::Configurable
  end

  context 'default settings' do
    context 'access_token' do
      it 'expires_in is 1.hour' do
        expect(config.access_token.expires_in).to eq 1.hour
      end

      it 'expires_in_infinite is false' do
        expect(config.access_token.expires_in_infinite.call).to eq false
      end

      it 'generator returns a token string with using Devise.friendly_token' do
        allow(Devise).to receive(:friendly_token).with(60).and_return('token')
        expect(config.access_token.generator.call).to eq 'token'
        expect(Devise).to have_received(:friendly_token).with(60)
        expect(config.access_token.generator).to be_a Proc
      end
    end

    context 'refresh_token' do
      it 'enabled is true' do
        expect(config.refresh_token.enabled).to eq true
      end

      it 'expires_in is 1.week' do
        expect(config.refresh_token.expires_in).to eq 1.week
      end

      it 'expires_in_infinite is false' do
        expect(config.refresh_token.expires_in_infinite.call).to eq false
      end

      it 'rotation_enabled is true' do
        expect(config.refresh_token.rotation_enabled).to eq true
      end

      it 'generator returns a token string with using Devise.friendly_token' do
        allow(Devise).to receive(:friendly_token).with(60).and_return('token')
        expect(config.refresh_token.generator.call).to eq 'token'
        expect(Devise).to have_received(:friendly_token).with(60)
        expect(config.refresh_token.generator).to be_a Proc
      end
    end

    context 'error_response' do
      it 'verbose_account_state is true' do
        expect(config.error_response.verbose_account_state).to eq true
      end
    end

    context 'paranoid' do
      it 'is false' do
        expect(config.paranoid).to eq false
      end
    end

    context 'sign_up' do
      it 'enabled is true' do
        expect(config.sign_up.enabled).to eq true
      end

      it 'extra_fields is an empty array' do
        expect(config.sign_up.extra_fields).to eq []
      end
    end

    context 'authorization' do
      it 'key is Authorization' do
        expect(config.authorization.key).to eq 'Authorization'
      end

      it 'scheme is Bearer' do
        expect(config.authorization.scheme).to eq 'Bearer'
      end

      it 'location is header' do
        expect(config.authorization.location).to eq :header
      end

      it 'params_key is access_token' do
        expect(config.authorization.params_key).to eq 'access_token'
      end
    end

    context 'base classes' do
      it 'base_token_model is Devise::Api::Token' do
        expect(config.base_token_model).to eq 'Devise::Api::Token'
      end

      it 'base_controller is DeviseController' do
        expect(config.base_controller).to eq '::DeviseController'
      end
    end

    context 'after callbacks' do
      it 'after_successful_sign_in is a proc' do
        expect(config.after_successful_sign_in).to be_a Proc
      end

      it 'after_successful_sign_up is a proc' do
        expect(config.after_successful_sign_up).to be_a Proc
      end

      it 'after_successful_refresh is a proc' do
        expect(config.after_successful_refresh).to be_a Proc
      end

      it 'after_successful_revoke is a proc' do
        expect(config.after_successful_revoke).to be_a Proc
      end
    end

    context 'before callbacks' do
      it 'before_sign_in is a proc' do
        expect(config.before_sign_in).to be_a Proc
      end

      it 'before_sign_up is a proc' do
        expect(config.before_sign_up).to be_a Proc
      end

      it 'before_refresh is a proc' do
        expect(config.before_refresh).to be_a Proc
      end

      it 'before_revoke is a proc' do
        expect(config.before_revoke).to be_a Proc
      end
    end
  end

  context 'overridden settings' do
    before do
      config.config.access_token.expires_in = 2.hours
      config.config.access_token.generator = proc { |_resource_owner| 'custom token' }
      config.config.refresh_token.enabled = false
      config.config.sign_up.enabled = false
      config.config.sign_up.extra_fields = [:name]
      config.config.authorization.location = :both
      config.config.refresh_token.rotation_enabled = false
      config.config.error_response.verbose_account_state = false
      config.config.paranoid = true
    end

    it 'reflects the overridden values' do
      expect(config.access_token.expires_in).to eq 2.hours
      expect(config.access_token.generator.call).to eq 'custom token'
      expect(config.refresh_token.enabled).to eq false
      expect(config.sign_up.enabled).to eq false
      expect(config.sign_up.extra_fields).to eq [:name]
      expect(config.authorization.location).to eq :both
      expect(config.refresh_token.rotation_enabled).to eq false
      expect(config.error_response.verbose_account_state).to eq false
      expect(config.paranoid).to eq true
    end

    it 'does not affect other instances' do
      other_config = described_class.new

      expect(other_config.access_token.expires_in).to eq 1.hour
      expect(other_config.refresh_token.enabled).to eq true
      expect(other_config.sign_up.enabled).to eq true
      expect(other_config.authorization.location).to eq :header
      expect(other_config.refresh_token.rotation_enabled).to eq true
      expect(other_config.error_response.verbose_account_state).to eq true
      expect(other_config.paranoid).to eq false
    end
  end
end
