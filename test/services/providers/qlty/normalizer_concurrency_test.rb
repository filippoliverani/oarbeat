# frozen_string_literal: true

require 'test_helper'

module Providers
  module Qlty
    class NormalizerConcurrencyTest < ActiveSupport::TestCase
      self.use_transactional_tests = false

      setup do
        ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })
        ProviderConnection.create!(provider: 'qlty', enabled: true)
      end

      teardown do
        AnalyzedFile.delete_all
        CodeAnalysisRun.delete_all
        ProviderConnection.delete_all
      end

      test 'an older report processed while a newer one is still being stored leaves the newer analyzed files' do
        newer_storing = Queue.new
        release_newer = Queue.new
        newer = in_thread do
          ApplicationRecord.transaction do
            normalize newer_report_without_cart
            newer_storing << true
            release_newer.pop
          end
        end
        newer_storing.pop
        older = in_thread { normalize report }

        older.join(0.5)
        release_newer << true
        [newer, older].each(&:join)

        assert_equal %w[app/models/user.rb app/services/checkout.rb], AnalyzedFile.order(:path).pluck(:path)
      end

      private

      def in_thread(&)
        Thread.new { ApplicationRecord.connection_pool.with_connection(&) }.tap { it.report_on_exception = false }
      end

      def normalize(payload)
        Normalizer.new.call(ProviderEvent.new(provider: 'qlty', event_type: 'report', payload:))
      end

      def report(changes = {})
        JSON.parse(file_fixture('providers/qlty/report.json').read).merge(changes)
      end

      def newer_report_without_cart
        newer = report('commit_sha' => 'b' * 40, 'analyzed_at' => '2026-12-12T10:25:00Z')
        newer['files'] = newer['files'].reject { it['path'] == 'app/javascript/cart.js' }
        newer
      end
    end
  end
end
