# frozen_string_literal: true

require 'test_helper'

module Providers
  module Heroku
    class PollerTest < ActiveSupport::TestCase
      API = 'https://api.heroku.com/apps/acme-shop'
      OTHER_API = 'https://api.heroku.com/apps/acme-api'

      setup do
        @connection = ProviderConnection.create!(
          provider: 'heroku', enabled: true, settings: { 'app_name' => 'acme-shop' },
          credentials: { 'api_token' => 't' }
        )
      end

      test 'a Heroku poll emits code releases with their slug commit and skips config releases' do
        fake_http.stub_get("#{API}/releases", headers: { 'Next-Range' => 'version ]88..; order=desc,max=100' }, body: [
                             release('r90', 'Deploy e5bd3914', slug_id: 's90', created_at: '2026-12-08T10:00:00Z'),
                             release('r89', 'Set FOO config vars', slug_id: 's88', created_at: '2026-12-08T09:00:00Z'),
                             release('r88', 'Deploy 7638417d', slug_id: 's88', created_at: '2026-12-01T09:00:00Z')
                           ])
        fake_http.stub_get("#{API}/slugs/s90",
                           body: { 'id' => 's90', 'commit' => 'e5bd3914e2e596debea16f433f57875b5b90bcd6' })

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal([['release:polled', 'r90', 'e5bd3914e2e596debea16f433f57875b5b90bcd6']],
                     envelopes.map { [it[:event_type], it[:payload]['data']['id'], it[:payload]['slug_commit']] })
        assert_equal ["#{API}/releases", "#{API}/slugs/s90"], fake_http.requests.map(&:first)
      end

      test 'a Heroku poll emits a promoted release without a commit when its slug is not found' do
        fake_http.stub_get("#{API}/releases", body: [
                             release('r91', 'Promote acme-shop-staging v142 7638417d',
                                     slug_id: 's91', created_at: '2026-12-08T10:00:00Z')
                           ])
        fake_http.stub_get("#{API}/slugs/s91", status: 404,
                                               body: { 'id' => 'not_found', 'message' => 'Slug not found.' })

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal([['r91', nil]], envelopes.map { [it[:payload]['data']['id'], it[:payload]['slug_commit']] })
      end

      test 'a Heroku poll emits a release created before the watermark that finished after it' do
        fake_http.stub_get("#{API}/releases", body: [
                             release('r92', 'Deploy e5bd3914', slug_id: 's92', created_at: '2026-12-06T23:50:00Z',
                                                               updated_at: '2026-12-07T00:10:00Z')
                           ])
        fake_http.stub_get("#{API}/slugs/s92", body: { 'id' => 's92', 'commit' => 'e5bd3914' })

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal(['poll:release:r92:2026-12-07T00:10:00Z'], envelopes.pluck(:external_id))
      end

      test 'a second Heroku poll skips a release already stored and does not fetch its slug again' do
        fake_http.stub_get("#{API}/releases", body: [
                             release('r90', 'Deploy e5bd3914', slug_id: 's90', created_at: '2026-12-08T10:00:00Z')
                           ])
        fake_http.stub_get("#{API}/slugs/s90", body: { 'commit' => 'e5bd3914' })
        Poller.new(connection).ingest_page(poll(since: Time.utc(2026, 12, 7)))

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_empty envelopes
        assert_equal ["#{API}/releases", "#{API}/slugs/s90", "#{API}/releases"], fake_http.requests.map(&:first)
      end

      test 'polls the releases of every configured app' do
        list_apps 'acme-shop, acme-api=acme/api'
        fake_http.stub_get("#{API}/releases", body: [
                             release('r90', 'Deploy e5bd3914', slug_id: 's90', created_at: '2026-12-08T10:00:00Z')
                           ])
        fake_http.stub_get("#{API}/slugs/s90", body: { 'commit' => 'e5bd3914' })
        fake_http.stub_get("#{OTHER_API}/releases", body: [
                             release('r7', 'Deploy 7638417d', slug_id: 's7', created_at: '2026-12-08T11:00:00Z',
                                                              app: 'acme-api')
                           ])
        fake_http.stub_get("#{OTHER_API}/slugs/s7", body: { 'commit' => '7638417d' })

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal %w[poll:release:r90:2026-12-08T10:00:00Z poll:release:r7:2026-12-08T11:00:00Z],
                     envelopes.pluck(:external_id)
      end

      test 'resumes a backfill from a cursor saved before apps became a list' do
        list_apps 'acme-shop, acme-api'
        fake_http.stub_get("#{API}/releases", body: [])
        fake_http.stub_get("#{OTHER_API}/releases", body: [])

        poll(since: Time.utc(2026, 12, 7), cursor: 'version ]88..; order=desc,max=100')

        assert_equal([["#{API}/releases", 'version ]88..; order=desc,max=100'],
                      ["#{OTHER_API}/releases", 'version ..; order=desc,max=100']],
                     fake_http.requests.map { |url, headers, _params| [url, headers['Range']] })
      end

      private

      attr_reader :connection

      def list_apps(names)
        connection.update!(settings: { 'app_name' => names })
      end

      def poll(since:, cursor: nil)
        poller = Poller.new(connection)
        [].tap do |envelopes|
          poller.each_page(since:, cursor:) { |page, _next_cursor| envelopes.concat(page) }
        end
      end

      def release(id, description, slug_id:, created_at:, updated_at: created_at, app: 'acme-shop') # rubocop:disable Metrics/ParameterLists -- one keyword per release field a test varies
        {
          'id' => id, 'version' => id.delete('r').to_i, 'description' => description, 'status' => 'succeeded',
          'app' => { 'name' => app }, 'slug' => { 'id' => slug_id },
          'created_at' => created_at, 'updated_at' => updated_at
        }
      end
    end
  end
end
