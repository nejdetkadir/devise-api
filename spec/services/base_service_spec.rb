# frozen_string_literal: true

require 'spec_helper'

# A host-app service outside the Devise::Api namespace, defined with the `class` keyword like real apps do
module HostAppServices
  class Probe < Devise::Api::BaseService
    option :params, type: Types::Hash

    def call
      Success(params)
    end
  end
end

RSpec.describe Devise::Api::BaseService do
  it 'does not define a top-level ::Types constant in the host application' do
    described_class # make sure the service layer is loaded

    expect(Object.const_defined?(:Types, false)).to be false
  end

  it 'exposes the namespaced dry-types module' do
    expect(Devise::Api::Types::Hash).to be_a(Dry::Types::Type)
  end

  it 'lets subclasses in any namespace keep writing Types::<type> (README host-service pattern)' do
    expect(HostAppServices::Probe.new(params: { a: 1 }).call).to eq(Dry::Monads::Success(a: 1))
    expect { HostAppServices::Probe.new(params: 'not a hash') }.to raise_error(Dry::Types::ConstraintError)
  end
end
