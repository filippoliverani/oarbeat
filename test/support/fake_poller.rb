# frozen_string_literal: true

class FakePoller < Providers::BasePoller
  LAST_PAGE = 3

  attr_reader :asked_since, :ingested

  def initialize(connection)
    super(connection, client: nil)
    @asked_since = []
    @ingested = []
    @failures = Hash.new { |hash, page| hash[page] = [] }
  end

  def fail_on(page, error, times: 1)
    failures[page].concat([error] * times)
  end

  def each_page(since:, cursor: nil)
    asked_since << since
    (cursor || 1).upto(LAST_PAGE) do |page|
      raise failures[page].shift if failures[page].any?

      yield [envelope(page)], (page + 1 unless page == LAST_PAGE)
    end
  end

  def ingest_page(envelopes)
    super
    ingested.concat(envelopes.pluck(:external_id))
  end

  private

  attr_reader :failures

  def envelope(page)
    { event_type: 'page', external_id: "page-#{page}", payload: { 'page' => page }, occurred_at: Time.current }
  end
end
