# frozen_string_literal: true

class HomeController < ApplicationController
  allow_unauthenticated_access

  def show
    return render(:signed_out, locals: { sign_in_required: consume_sign_in_required }) unless authenticated?

    @filters = Metrics::Filters.from_params(params)
  end

  private

  def consume_sign_in_required
    required = flash[:sign_in_required].present?
    flash.delete(:sign_in_required)
    required
  end
end
