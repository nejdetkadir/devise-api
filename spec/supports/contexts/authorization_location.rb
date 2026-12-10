# frozen_string_literal: true

# The default authorization.location is :header; specs exercising token params opt into :both explicitly
RSpec.shared_context 'with tokens accepted in params' do
  around do |example|
    Devise.api.config.authorization.location = :both
    example.run
  ensure
    Devise.api.config.authorization.location = :header
  end
end
