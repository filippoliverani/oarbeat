# frozen_string_literal: true

class HotspotsController < ApplicationController
  def index
    @filters = Metrics::Filters.from_params(params)
    hotspots = Metrics::Hotspots.new(**@filters.query_args)
    # Rows are grouped and ranked in SQL, so Pagy gets the count and an empty list, and the query takes its offset.
    @pagy, = pagy(:offset, [], count: hotspots.file_count, limit: 50)
    @hotspots = hotspots.call(limit: @pagy.limit, offset: @pagy.offset)
  end
end
