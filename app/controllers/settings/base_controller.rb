# frozen_string_literal: true

module Settings
  class BaseController < ApplicationController
    before_action :require_admin
  end
end
