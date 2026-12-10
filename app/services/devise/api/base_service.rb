# frozen_string_literal: true

require 'dry/monads/all'
require 'dry-initializer'

module Devise
  module Api
    class BaseService
      # Constant lookup walks a class's ancestors, so services inheriting BaseService (including host-app
      # services in other namespaces) can keep writing `Types::Hash` without a global ::Types constant.
      Types = Devise::Api::Types

      extend Dry::Initializer

      include Dry::Monads
      include Dry::Monads::Do
    end
  end
end
