# frozen_string_literal: true

module MarkersHelper
  def chart_markers(annotations, bucket_dates, granularity, scale:)
    raise ArgumentError, "unknown scale: #{scale.inspect}" unless %i[category time].include?(scale)

    event_buckets = annotations.map { Metrics::Base.bucket(it.occurred_on, granularity) }
    (bucket_dates & event_buckets).each_with_index.to_h do |bucket, index|
      ["event#{index}", marker_line(marker_value(bucket, bucket_dates, scale))]
    end
  end

  def marker_positions(annotations, filters)
    annotations.map { [(it.occurred_on - filters.start_date).to_f / filters.days, it] }
  end

  private

  def marker_line(value)
    { type: 'line', scaleID: 'x', value: }
  end

  def marker_value(bucket, bucket_dates, scale)
    scale == :category ? bucket_dates.index(bucket) : bucket.iso8601
  end
end
