# frozen_string_literal: true

namespace :devise_api do
  namespace :tokens do
    desc 'Delete devise-api token rows whose access and refresh tokens have both expired'
    task prune: :environment do
      model = Devise.api.config.base_token_model.constantize
      puts "devise-api: pruned #{model.prune!} expired token rows"
    end
  end
end
