# frozen_string_literal: true

class WorkInProgress
  class LargestPullRequests
    LIMIT = 5

    Row = Data.define(:pull_request, :state, :ci, :hotspot_count)

    def initialize(rows, hotspot_paths:, limit: LIMIT)
      @rows = rows
      @hotspot_paths = hotspot_paths.to_set
      @limit = limit
    end

    def call
      largest.map do |row|
        Row.new(pull_request: row.pull_request, state: row.state, ci: row.ci,
                hotspot_count: stored_paths[row.pull_request.id]&.count { hotspot_paths.include?(it) })
      end
    end

    private

    attr_reader :hotspot_paths, :limit, :rows

    def largest
      @largest ||= rows.uniq { it.pull_request.id }.select { open_by_contributor?(it.pull_request) }
                       .min_by(limit) { [-it.pull_request.loc, it.pull_request.number] }
    end

    def open_by_contributor?(pull_request)
      pull_request.state == 'open' && !Contributor.excluded?(pull_request.author)
    end

    def stored_paths
      @stored_paths ||= PullRequestFile.where(pull_request_id: largest.map { it.pull_request.id })
                                       .pluck(:pull_request_id, :path)
                                       .group_by(&:first).transform_values { it.map(&:last) }
    end
  end
end
