# frozen_string_literal: true

require 'test_helper'

class ProviderEventTest < ActiveSupport::TestCase
  test 'clearing expired events deletes the processed ones stored over 90 days ago, reprocessed since or not' do
    create_event('processed', stored: 91.days.ago, processed_at: 91.days.ago)
    create_event('reprocessed', stored: 91.days.ago, processed_at: 1.day.ago)
    create_event('recent', stored: 89.days.ago, processed_at: 89.days.ago)

    ProviderEvent.expired.delete_all

    assert_equal %w[recent], ProviderEvent.pluck(:external_id)
  end

  test 'clearing expired events keeps failed and unprocessed ones, including one that failed when reprocessed' do
    create_event('failed', stored: 91.days.ago, error_message: 'KeyError: key not found')
    create_event('failed-again', stored: 91.days.ago, processed_at: 91.days.ago, error_message: 'KeyError: action')
    create_event('unprocessed', stored: 91.days.ago)

    ProviderEvent.expired.delete_all

    assert_equal %w[failed failed-again unprocessed], ProviderEvent.order(:external_id).pluck(:external_id)
  end

  private

  def create_event(external_id, stored:, **)
    ProviderEvent.create!(provider: 'github', event_type: 'pull_request', external_id:, payload: {},
                          occurred_at: stored, created_at: stored, **)
  end
end
