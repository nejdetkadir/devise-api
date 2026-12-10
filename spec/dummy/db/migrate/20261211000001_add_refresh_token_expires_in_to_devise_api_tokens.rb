# frozen_string_literal: true

class AddRefreshTokenExpiresInToDeviseApiTokens < ActiveRecord::Migration[7.0]
  def change
    add_column :devise_api_tokens, :refresh_token_expires_in, :integer, null: true
  end
end
