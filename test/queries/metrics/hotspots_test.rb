# frozen_string_literal: true

require 'test_helper'

module Metrics
  class HotspotsTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per planned Verify entry of M5 and the Qlty plan
    setup do
      travel_to Time.utc(2026, 12, 10, 12)
    end

    test 'ranks files by lines changed across the pull requests merged in the range' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [50, 10] })
      merged_with_files(2, Time.utc(2026, 11, 12), files: { 'a.rb' => [40, 20] })
      merged_with_files(3, Time.utc(2026, 11, 20), files: { 'b.rb' => [200, 100] })
      merged_with_files(4, Time.utc(2026, 10, 20), files: { 'a.rb' => [500, 0] })

      result = hotspots.call

      assert_equal([['b.rb', 300, 1], ['a.rb', 120, 2]],
                   result.rows.map { [it.path, it.lines_changed, it.pull_request_count] })
      assert_equal [3, 2], [result.count, result.file_count]
    end

    test 'top_files lists the highest ranked files in rank order and leaves files that are not code out' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'app/a.rb' => [300, 0], 'spec/a_spec.rb' => [900, 0] })
      merged_with_files(2, Time.utc(2026, 11, 12), files: { 'app/b.rb' => [100, 0] })
      merged_with_files(3, Time.utc(2026, 11, 20), files: { 'app/c.rb' => [50, 0] })

      assert_equal ['app/a.rb', 'app/b.rb'], hotspots.top_files(limit: 2).map(&:last)
    end

    test 'returns the files past an offset, up to the limit, and counts every file' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [40, 0], 'b.rb' => [30, 0], 'c.rb' => [20, 0],
                                                           'd.rb' => [10, 0] })

      result = hotspots.call(limit: 2, offset: 1)

      assert_equal %w[b.rb c.rb], result.rows.map(&:path)
      assert_equal 4, result.file_count
    end

    test 'leaves generated files out of the ranking and the file count' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: {
                          'Gemfile.lock' => [400, 300], 'web/yarn.lock' => [900, 800], 'db/schema.rb' => [200, 100],
                          'vendor/javascript/chart.js' => [5000, 0], 'db/sample.sql' => [800, 0],
                          'db/schema_cache.yml' => [700, 0], 'app/assets/builds/tailwind.css' => [900, 0],
                          'public/chart.min.js' => [600, 0], 'app/services/vendor_sync.rb' => [30, 10]
                        })

      result = hotspots.call

      assert_equal ['app/services/vendor_sync.rb'], result.rows.map(&:path)
      assert_equal [1, 1], [result.count, result.file_count]
    end

    test 'leaves test files and cassettes out of the ranking and the file count' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: {
                          'spec/services/order_spec.rb' => [400, 0], 'test/models/user_test.rb' => [300, 0],
                          'spec/javascript/edit.spec.js' => [300, 0], 'spec/cassettes/a/b.yml' => [900, 0],
                          'spec/fixtures/vcr_cassettes/c.yml' => [900, 0], 'src/__tests__/d.tsx' => [50, 0],
                          'web/e.test.tsx' => [50, 0], 'res/load_test/checkout.json' => [380, 0],
                          'app/javascript/__snapshots__/f.snap' => [90, 0], 'app/models/contest.rb' => [20, 0],
                          'lib/tasks/test.rake' => [10, 0]
                        })
      merged_with_files(2, Time.utc(2026, 11, 6), files: { 'spec/models/only_spec.rb' => [100, 0] })

      result = hotspots.call

      assert_equal ['app/models/contest.rb', 'lib/tasks/test.rake'], result.rows.map(&:path)
      assert_equal [1, 2], [result.count, result.file_count]
    end

    test 'leaves configuration files out of the ranking and the file count' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: {
                          'package.json' => [400, 0], 'web/package.json' => [300, 0], '.coderabbit.yaml' => [300, 0],
                          '.rubocop.yml' => [200, 0], 'config/reporting_access.yml' => [200, 0],
                          '.circleci/config.yml' => [700, 0], 'config/locales/en.yml' => [800, 0], 'Gemfile' => [40, 0],
                          'bin/docker-setup' => [350, 0], 'tailwind.config.js' => [270, 0], '.env.sample' => [20, 0],
                          'docker-compose.yml' => [300, 0], 'Procfile.dev' => [5, 0],
                          'config/credentials/key.pem' => [30, 0], 'config/routes.rb' => [20, 0],
                          'config/ci.rb' => [10, 0]
                        })

      result = hotspots.call

      assert_equal ['config/routes.rb', 'config/ci.rb'], result.rows.map(&:path)
      assert_equal [1, 2], [result.count, result.file_count]
    end

    test 'leaves docs, data files, images, migrations and one-off tasks out of the ranking and the file count' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: {
                          'README.md' => [700, 0], '.agents/plans/fetch.md' => [400, 0], 'docs/guide.html' => [250, 0],
                          'lib/tasks/temporary/order_numbers.csv' => [347_760, 0], 'public/robots.txt' => [5, 0],
                          'db/migrate/20261201000000_add_rank.rb' => [60, 0], 'lib/tasks/db.rake' => [30, 0],
                          'lib/tasks/temporary/backfill.rake' => [535, 0], 'app/assets/images/logo.svg' => [90, 0],
                          'app/assets/fonts/inter.woff2' => [0, 0]
                        })

      result = hotspots.call

      assert_equal ['lib/tasks/db.rake'], result.rows.map(&:path)
      assert_equal [1, 1], [result.count, result.file_count]
    end

    test 'counts a failed deploy once for a file however many of its pull requests that deploy shipped' do
      deployment = deploy('rel-1', at: Time.utc(2026, 11, 15))
      Incident.create!(external_id: 'mon-1:cycle-1', triggered_at: Time.utc(2026, 11, 15, 1), deployment:)
      shipped(merged_with_files(1, Time.utc(2026, 11, 10), files: { 'a.rb' => [10, 0] }), deployment)
      shipped(merged_with_files(2, Time.utc(2026, 11, 11), files: { 'a.rb' => [10, 0] }), deployment)

      row = hotspots.call.rows.sole

      assert_equal [2, 1, 1], [row.pull_request_count, row.deploy_count, row.failed_deploy_count]
    end

    test 'a file shipped only by healthy deploys reports zero failed deploys, and one whose pull request is not ' \
         'deployed reports zero deploys' do
      shipped(merged_with_files(1, Time.utc(2026, 11, 10), files: { 'a.rb' => [100, 0] }),
              deploy('rel-1', at: Time.utc(2026, 11, 15)))
      merged_with_files(2, Time.utc(2026, 11, 11), files: { 'b.rb' => [10, 0] })

      result = hotspots.call

      assert_equal([['a.rb', 1, 0], ['b.rb', 0, 0]],
                   result.rows.map { [it.path, it.deploy_count, it.failed_deploy_count] })
    end

    test 'counts a failed deploy that happened after the range ended' do
      deployment = deploy('rel-1', at: Time.utc(2026, 12, 3))
      deploy('rel-2', at: Time.utc(2026, 12, 3, 1), is_rollback: true)
      shipped(merged_with_files(1, Time.utc(2026, 11, 28), files: { 'a.rb' => [10, 0] }), deployment)

      row = hotspots.call.rows.sole

      assert_equal [1, 1], [row.deploy_count, row.failed_deploy_count]
    end

    test 'applies the attribution filter' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [100, 0] }, attribution: :agent)
      merged_with_files(2, Time.utc(2026, 11, 6), files: { 'b.rb' => [300, 0] }, attribution: :human)

      result = hotspots(attribution: 'agent').call

      assert_equal ['a.rb'], result.rows.map(&:path)
      assert_equal [1, 1], [result.count, result.file_count]
    end

    test 'counts the pull requests merged in the range under the filters, with or without file data' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [10, 0] }, attribution: :agent)
      merged_with_files(2, Time.utc(2026, 11, 6), files: {}, attribution: :agent)
      merged_with_files(3, Time.utc(2026, 11, 7), files: { 'b.rb' => [10, 0] }, attribution: :human)
      merged_with_files(4, Time.utc(2026, 10, 20), files: {}, attribution: :agent)

      result = hotspots(attribution: 'agent').call

      assert_equal [2, 1], [result.merged_count, result.count]
    end

    test 'ranks hotspots by lines changed times complexity' do
      track_repository
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [200, 100], 'b.rb' => [60, 40] })
      analyzed('a.rb', complexity: 10, smells: 0, debt_minutes: 0)
      analyzed('b.rb', complexity: 80, smells: 2, debt_minutes: 650)

      rows = hotspots.call.rows

      assert_equal([['b.rb', 80, 2, 650, 8000, 'F'], ['a.rb', 10, 0, 0, 3000, 'A']],
                   rows.map { [it.path, it.complexity, it.smells, it.debt_minutes, it.rank, it.rating] })
    end

    test 'ranks a file that is not analyzed after every analyzed file, by lines changed' do
      track_repository
      merged_with_files(1, Time.utc(2026, 11, 5), files: {
                          'view.erb' => [900, 0], 'spec.rb' => [500, 0], 'c.rb' => [10, 0]
                        })
      analyzed('c.rb', complexity: 0)

      rows = hotspots.call.rows

      assert_equal([['c.rb', 0, 0, 'A'], ['view.erb', nil, nil, nil], ['spec.rb', nil, nil, nil]],
                   rows.map { [it.path, it.complexity, it.rank, it.rating] })
    end

    test 'a file analyzed in another repository gives a hotspot no complexity' do
      track_repository
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [10, 0] })
      analyzed('a.rb', complexity: 40, repository: 'other/repo')

      rows = hotspots.call.rows

      assert_equal([['a.rb', nil]], rows.map { [it.path, it.complexity] })
    end

    test 'the same path in two repositories is two files' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'app/a.rb' => [30, 0] })
      merged_with_files(2, Time.utc(2026, 11, 6), files: { 'app/a.rb' => [20, 0] }, repository: 'acme/api')

      result = hotspots.call

      assert_equal([['acme/shop', 'app/a.rb', 30], ['acme/api', 'app/a.rb', 20]],
                   result.rows.map { [it.repository, it.path, it.lines_changed] })
      assert_equal [2, 2], [result.file_count, result.stored_file_count]
    end

    test 'a file is ranked with the complexity of its own repository' do
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'app/a.rb' => [10, 0] })
      merged_with_files(2, Time.utc(2026, 11, 6), files: { 'app/a.rb' => [10, 0] }, repository: 'acme/api')
      analyzed('app/a.rb', complexity: 2)
      analyzed('app/a.rb', complexity: 9, repository: 'acme/api')

      rows = hotspots.call.rows

      assert_equal([['acme/api', 9, 90], ['acme/shop', 2, 20]], rows.map { [it.repository, it.complexity, it.rank] })
    end

    test 'a hotspot sorted by another column keeps its place in the rank order of the range' do
      three_ranked_files

      rows = hotspots.call(sort: sort('smells')).rows

      assert_equal([['c.rb', 3], ['a.rb', 2], ['b.rb', 1]], rows.map { [it.path, it.position] })
    end

    test 'peaks are the largest rank and lines changed in the range, on any page and under any sort' do
      three_ranked_files

      result = hotspots.call(limit: 1, offset: 1, sort: sort('smells', 'asc'))

      assert_equal [['a.rb'], 3000, 300], [result.rows.map(&:path), result.peak_rank, result.peak_lines_changed]
    end

    test 'a hotspot sort puts files with no complexity last in both directions' do
      track_repository
      report
      merged_with_files(1, Time.utc(2026, 11, 5),
                        files: { 'a.rb' => [10, 0], 'b.rb' => [10, 0], 'view.erb' => [10, 0] })
      analyzed('a.rb', complexity: 5)
      analyzed('b.rb', complexity: 9)

      orders = %w[desc asc].map { |dir| hotspots.call(sort: sort('complexity', dir)).rows.map(&:path) }

      assert_equal [%w[b.rb a.rb view.erb], %w[a.rb b.rb view.erb]], orders
    end

    private

    def three_ranked_files
      track_repository
      report
      merged_with_files(1, Time.utc(2026, 11, 5), files: { 'a.rb' => [200, 0], 'b.rb' => [100, 0], 'c.rb' => [300, 0] })
      analyzed('a.rb', complexity: 10, smells: 2)
      analyzed('b.rb', complexity: 30, smells: 1)
      analyzed('c.rb', complexity: 1, smells: 3)
    end

    def sort(key, dir = 'desc')
      ListSort.from_params({ sort: key, dir: }, columns: hotspots.sort_columns, default: 'rank')
    end

    def report
      CodeAnalysisRun.create!(repository: 'acme/shop', commit_sha: 'a' * 40, analyzed_at: Time.utc(2026, 11, 20),
                              smells_count: 0, duplication_smells_count: 0, debt_minutes: 0, complexity: 0, lines: 1)
    end

    def hotspots(**scope)
      Hotspots.new(start_date: Date.new(2026, 11, 1), end_date: Date.new(2026, 11, 30), **scope)
    end

    def merged_with_files(number, merged_at, files:, repository: 'acme/shop', **attributes)
      pull_request = PullRequest.create!(external_id: "pr-#{number}", number:, repository:,
                                         opened_at: merged_at - 1.day, merged_at:,
                                         merge_commit_sha: "merge-#{number}", **attributes)
      files.each do |path, (additions, deletions)|
        pull_request.pull_request_files.create!(path:, additions:, deletions:)
      end
      pull_request
    end

    def track_repository
      ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })
    end

    def analyzed(path, complexity:, smells: 0, debt_minutes: 0, repository: 'acme/shop')
      AnalyzedFile.create!(repository:, path:, complexity:, smells:, debt_minutes:)
    end

    def deploy(external_id, at:, is_rollback: false)
      Deployment.create!(external_id:, deployed_at: at, status: 'succeeded', is_rollback:)
    end

    def shipped(pull_request, deployment)
      Commit.create!(sha: pull_request.merge_commit_sha, deployment:)
    end
  end
end
