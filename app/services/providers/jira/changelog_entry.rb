# frozen_string_literal: true

module Providers
  module Jira
    class ChangelogEntry
      def self.from_history(history)
        new(id: history['id'], items: history['items'], changed_at: Time.zone.parse(history['created']))
      end

      def initialize(items:, changed_at:, id: nil)
        @id = id
        @status_items = Array(items).select { it['field'] == 'status' }
        @changed_at = changed_at
      end

      def status_item
        status_items.first
      end

      def status_changes
        status_items.map { [it['toString'], changed_at] }
      end

      def row
        return unless status_item

        {
          external_id: id.to_s, from_status: status_item['fromString'], to_status: status_item['toString'],
          changed_at:
        }
      end

      private

      attr_reader :changed_at, :id, :status_items
    end
  end
end
