# frozen_string_literal: true

class WorkInProgress
  class LargestPullRequests
    LIMIT = 5

    Row = Data.define(:pull_request, :state, :ci, :hotspot_count)

    def initialize(rows, hotspot_files:, limit: LIMIT)
      @rows = rows
      @hotspot_files = hotspot_files.to_set
      @limit = limit
    end

    def call
      largest.map do |row|
        Row.new(pull_request: row.pull_request, state: row.state, ci: row.ci,
                hotspot_count: stored_files[row.pull_request.id]&.count { hotspot_files.include?(it) })
      end
    end

    private

    attr_reader :hotspot_files, :limit, :rows

    def largest
      @largest ||= rows.uniq { it.pull_request.id }.select { open_by_contributor?(it.pull_request) }
                       .min_by(limit) { [-it.pull_request.loc, it.pull_request.number] }
    end

    def open_by_contributor?(pull_request)
      pull_request.state == 'open' && !Contributor.excluded?(pull_request.author)
    end

    def stored_files
      @stored_files ||= PullRequestFile.joins(:pull_request).where(pull_request_id: largest.map { it.pull_request.id })
                                       .pluck(:pull_request_id, *Metrics::Hotspots::FILE)
                                       .group_by(&:first).transform_values { |rows| rows.map { it.drop(1) } }
    end
  end
end
