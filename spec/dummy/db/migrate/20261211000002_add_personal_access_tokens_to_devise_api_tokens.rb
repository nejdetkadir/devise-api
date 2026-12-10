# frozen_string_literal: true

class AddPersonalAccessTokensToDeviseApiTokens < ActiveRecord::Migration[7.0]
  def change
    add_column :devise_api_tokens, :kind, :string, null: false, default: 'session'
    add_column :devise_api_tokens, :name, :string, null: true
    add_column :devise_api_tokens, :last_used_at, :datetime, null: true
    change_column_null :devise_api_tokens, :expires_in, true
  end
end
