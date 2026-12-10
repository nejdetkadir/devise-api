# frozen_string_literal: true

require 'dry-types'

module Devise
  module Api
    # dry-types used by the service objects' `option ... type:` declarations. Namespaced so the gem does not
    # define (or mix Dry types into) a top-level ::Types constant in host applications.
    module Types
      include Dry.Types()
    end
  end
end
