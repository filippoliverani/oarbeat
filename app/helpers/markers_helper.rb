# frozen_string_literal: true

module MarkersHelper
  def category_scale_markers(annotations, bucket_dates, granularity)
    marked_buckets = bucket_dates & annotations.map { it.bucket(granularity) }
    marker_lines(marked_buckets.map { bucket_dates.index(it) })
  end

  def time_scale_markers(annotations, bucket_dates, granularity)
    marked_buckets = bucket_dates & annotations.map { it.bucket(granularity) }
    marker_lines(marked_buckets.map(&:iso8601))
  end

  def marker_positions(annotations, filters)
    annotations.map { [(it.occurred_on - filters.start_date).to_f / filters.days, it] }
  end

  private

  def marker_lines(values)
    values.each_with_index.to_h { |value, index| ["event#{index}", { type: 'line', scaleID: 'x', value: }] }
  end
end
