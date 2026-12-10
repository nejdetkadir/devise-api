# frozen_string_literal: true

Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Defines the root path route ("/")
  # root "articles#index"

  devise_for :users
  devise_for :admin_users
  get :home, to: 'home#index'
  get :user_only, to: 'user_only#index'
  get :devise_helpers, to: 'devise_helpers#index'
end
