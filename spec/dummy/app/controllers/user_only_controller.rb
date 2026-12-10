# frozen_string_literal: true

# Accepts only User tokens (scoped helper); HomeController is the unscoped variant
class UserOnlyController < ApplicationController
  skip_before_action :verify_authenticity_token, raise: false
  before_action -> { authenticate_devise_api_token!(:user) }

  def index
    render json: { owner: current_devise_api_user.class.name }
  end
end
