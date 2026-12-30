# frozen_string_literal: true

module Providers
  module Jira
    class Normalizer < BaseNormalizer
      handle 'jira:issue_created', with: :issue_created
      handle 'jira:issue_updated', with: :issue_event
      handle 'issue:polled', with: :polled_issue

      private

      def issue_created(payload)
        creation = [payload.dig('issue', 'fields', 'status', 'name'), event_time(payload)]
        store_issue(payload['issue'], [creation, *webhook_status_changes(payload)]) do |stored|
          add_status_changes(stored, [creation_row(*creation)])
        end
      end

      def issue_event(payload)
        store_issue(payload['issue'], webhook_status_changes(payload))
      end

      def webhook_status_changes(payload)
        ChangelogEntry.new(items: payload.dig('changelog', 'items'), changed_at: event_time(payload)).status_changes
      end

      def event_time(payload)
        Time.zone.at(payload['timestamp'].to_i / 1000.0)
      end

      def polled_issue(payload)
        entries = Array(payload['changelog']).map { ChangelogEntry.from_history(it) }
        issue = payload['issue']
        creation = creation_status(issue, entries)
        store_issue(issue, [*creation, *entries.flat_map(&:status_changes)]) do |stored|
          overwrite_status_changes(stored, [*creation.map { creation_row(*it) }, *entries.filter_map(&:row)])
        end
      end

      def creation_status(issue, entries)
        return [] unless (created = issue.dig('fields', 'created'))

        first_change = entries.filter_map(&:status_item).first
        [[first_change ? first_change['fromString'] : issue.dig('fields', 'status', 'name'), Time.zone.parse(created)]]
      end

      def creation_row(status, at)
        { external_id: 'created', from_status: nil, to_status: status, changed_at: at }
      end

      def store_issue(issue, status_changes)
        return :ignored unless in_project?(issue['key'])

        fields = issue['fields']
        stored = upsert(Issue, issue_attributes(issue['key'], fields), unique_by: :external_id) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
        clear_removed_values(issue['key'], fields)
        record_started_at(issue['key'], status_changes)
        yield stored if block_given?
        record_identity(fields['assignee'])
      end

      def issue_attributes(key, fields)
        {
          external_id: key, issue_type: fields.dig('issuetype', 'name'), status: fields.dig('status', 'name'),
          title: fields['summary'], assignee: fields.dig('assignee', 'displayName'),
          assignee_account_id: fields.dig('assignee', 'accountId'), completed_at: fields['resolutiondate']
        }
      end

      def clear_removed_values(key, fields)
        issue = Issue.where(external_id: key)
        issue.update_all(completed_at: nil) if fields.key?('resolutiondate') && fields['resolutiondate'].nil? # rubocop:disable Rails/SkipsModelValidations -- a reopened issue must lose completed_at, which upsert drops
        issue.update_all(assignee: nil, assignee_account_id: nil) if fields.key?('assignee') && fields['assignee'].nil? # rubocop:disable Rails/SkipsModelValidations -- an unassigned issue must lose its assignee, which upsert drops
      end

      def record_started_at(key, status_changes)
        started_at = status_changes.filter_map { |status, at| at if in_progress?(status) }.min
        return unless started_at

        Issue.where(external_id: key).where('started_at IS NULL OR started_at > ?', started_at)
             .update_all(started_at:) # rubocop:disable Rails/SkipsModelValidations -- only an earlier start may move started_at
      end

      def add_status_changes(issue, rows)
        issue.status_changes.insert_all(rows_with_status(rows), unique_by: %i[issue_id external_id]) # rubocop:disable Rails/SkipsModelValidations -- a webhook row never replaces a polled one
      end

      def overwrite_status_changes(issue, rows)
        issue.status_changes.upsert_all(rows_with_status(rows), unique_by: %i[issue_id external_id]) # rubocop:disable Rails/SkipsModelValidations -- the poll is authoritative and overwrites
      end

      def rows_with_status(rows)
        rows.select { it[:to_status].present? }
      end

      def record_identity(assignee)
        return unless (account_id = assignee&.dig('accountId'))

        upsert(JiraIdentity, { account_id:, display_name: assignee['displayName'] }, unique_by: :account_id) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
      end

      def in_project?(key)
        key.to_s.split('-').first.to_s.casecmp?(connection.setting('project_key').to_s)
      end

      def in_progress?(status)
        in_progress_statuses.any? { it.casecmp?(status.to_s) }
      end

      def in_progress_statuses
        @in_progress_statuses ||= Issue.in_progress_statuses
      end
    end
  end
end
