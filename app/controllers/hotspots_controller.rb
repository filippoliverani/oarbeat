# frozen_string_literal: true

class HotspotsController < ApplicationController
  def index
    @filters = Metrics::Filters.from_params(params)
    hotspots = Metrics::Hotspots.new(**@filters.query_args)
    @sort = list_sort(hotspots.sort_columns)
    # Rows are grouped and ranked in SQL, so Pagy gets the count and an empty list, and the query takes its offset.
    @pagy, = pagy(:offset, [], count: hotspots.file_count, limit: 50)
    return redirect_to(@pagy.page_url(:last)) if @pagy.page > @pagy.last

    @hotspots = hotspots.call(limit: @pagy.limit, offset: @pagy.offset, sort: @sort)
  end

  private

  def list_sort(columns)
    ListSort.from_params(params, columns:, default: columns.first.key)
  end
end
