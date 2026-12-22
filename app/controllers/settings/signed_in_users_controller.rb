# frozen_string_literal: true

module Settings
  class SignedInUsersController < BaseController
    def index
      @users = User.where(id: Session.unexpired.select(:user_id)).order(:github_login)
    end

    def destroy
      user = User.find(params.expect(:id))
      user.sessions.destroy_all

      redirect_to settings_signed_in_users_path, notice: t('.signed_out', login: user.github_login), status: :see_other
    end
  end
end
