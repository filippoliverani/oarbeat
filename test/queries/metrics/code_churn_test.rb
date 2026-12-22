# frozen_string_literal: true

require 'test_helper'

module Metrics
  class CodeChurnTest < ActiveSupport::TestCase
    setup do
      travel_to Time.utc(2026, 12, 10, 12)
    end

    test 'lines deleted from the same file by a later pull request within 14 days count as churn' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [100, 0] })
      merged_with_files(2, Time.utc(2026, 11, 10), files: { 'a.rb' => [0, 30] })

      result = churn.call

      assert_in_delta 30.0, result.churn_percent
      assert_equal [100, 30, 2], [result.added, result.churned, result.count]
    end

    test 'churn is capped at the lines the pull request added' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [100, 0] })
      merged_with_files(2, Time.utc(2026, 11, 10), files: { 'a.rb' => [0, 500] })

      result = churn.call

      assert_in_delta 100.0, result.churn_percent
    end

    test 'deletions after 14 days or on other files do not count' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [100, 0] })
      merged_with_files(2, Time.utc(2026, 11, 20), files: { 'a.rb' => [0, 30] })
      merged_with_files(3, Time.utc(2026, 11, 6), files: { 'b.rb' => [0, 30] })

      result = churn.call

      assert_in_delta 0.0, result.churn_percent
    end

    test 'a later change to the same path in another repository is not churn' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [100, 0] }, repository: 'acme/shop')
      merged_with_files(2, Time.utc(2026, 11, 10), files: { 'a.rb' => [0, 30] }, repository: 'acme/api')

      result = churn.call

      assert_in_delta 0.0, result.churn_percent
    end

    test 'pull requests merged less than 14 days ago are left out' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [100, 0] })
      merged_with_files(2, Time.utc(2026, 11, 30), files: { 'a.rb' => [50, 0] })

      result = churn.call

      assert_equal [1, 100], [result.count, result.added]
    end

    test 'returns nil with no merged pull requests' do
      result = churn.call

      assert_equal [nil, 0], [result.churn_percent, result.count]
    end

    test 'applies the attribution filter' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [100, 0] }, attribution: :agent)
      merged_with_files(2, Time.utc(2026, 11, 5), files: { 'b.rb' => [100, 0] }, attribution: :human)
      merged_with_files(3, Time.utc(2026, 11, 10), files: { 'a.rb' => [0, 40] }, attribution: :human)

      result = churn(attribution: 'agent').call

      assert_equal 1, result.count
      assert_in_delta 40.0, result.churn_percent
    end

    private

    def churn(**scope)
      CodeChurn.new(start_date: Date.new(2026, 11, 1), end_date: Date.new(2026, 11, 30), **scope)
    end

    def merged_with_files(number, merged_at, files:, **attributes)
      pull_request = PullRequest.create!(external_id: "pr-#{number}", number:, opened_at: merged_at - 1.day,
                                         merged_at:, **attributes)
      files.each do |path, (additions, deletions)|
        pull_request.pull_request_files.create!(path:, additions:, deletions:)
      end
    end
  end
end
