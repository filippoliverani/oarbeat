# frozen_string_literal: true

class User < ApplicationRecord
  self.ignored_columns += ['role']

  has_many :sessions, dependent: :destroy

  def self.from_omniauth(auth, first_admin_login: nil)
    find_or_initialize_by(github_uid: auth.uid).tap do |user|
      user.admin = true if first_admin?(auth.info.nickname, first_admin_login)
      user.update!(github_login: auth.info.nickname, name: auth.info.name, avatar_url: auth.info.image)
    end
  end

  def self.first_admin?(login, first_admin_login)
    first_admin_login.present? && login.casecmp?(first_admin_login) && !exists?(admin: true)
  end
  private_class_method :first_admin?

  def own_login?(login)
    login.present? && github_login == login
  end
end
