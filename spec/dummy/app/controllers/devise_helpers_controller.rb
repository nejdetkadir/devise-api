# frozen_string_literal: true

# Uses Devise's own helpers; works with access tokens only when api.warden_strategy is enabled
class DeviseHelpersController < ApplicationController
  skip_before_action :verify_authenticity_token, raise: false
  before_action :authenticate_user!

  def index
    render json: { user_id: current_user.id, signed_in: user_signed_in? }
  end
end
