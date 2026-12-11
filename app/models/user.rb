# frozen_string_literal: true

class User < ApplicationRecord
  self.ignored_columns += ['role']

  has_many :sessions, dependent: :destroy

  def self.from_omniauth(auth)
    find_or_initialize_by(github_uid: auth.uid).tap do |user|
      user.update!(github_login: auth.info.nickname, name: auth.info.name, avatar_url: auth.info.image)
    end
  end
end
